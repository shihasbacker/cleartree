#include <QClipboard>
#include <QDir>
#include <QScopeGuard>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QProcess>
#include <QDateTime>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlExpression>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QtQuickTest/quicktest.h>
#include <QQmlComponent>
#include <QTcpServer>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QXmlStreamReader>
#include <QtTest>
#include <optional>

#include "appicon.h"
#include "backend.h"
#include "diffhighlighter.h"
#include "filepicker.h"
#include "offline.h"
#include "theme.h"
#include "translator.h"

namespace {

bool write(const QString &path, const QByteArray &contents) {
    QFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(contents) == contents.size();
}

int lines(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? file.readAll().count('\n') : 0;
}

// The window's item with this objectName. What a Repeater, ListView or Loader
// makes isn't a QObject child of the window, so findChild never finds it; walk
// the items instead. Popups aren't items: find those with findChild.
QQuickItem *item(QQuickItem *from, const QString &name) {
    for (auto *child : from->childItems()) {
        if (child->objectName() == name)
            return child;
        if (auto *found = item(child, name))
            return found;
    }
    return nullptr;
}

// A hyprctl that answers with response.json beside it and counts its calls.
QString fakeHyprctl(const QString &directory) {
    const QString command = directory + "/hyprctl";
    write(command, "#!/bin/bash\necho >> '" + directory.toUtf8() + "/calls'\ncat '" + directory.toUtf8()
                       + "/response.json'\n");
    QFile::setPermissions(command, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return command;
}

// Runs git in a test repository and returns its output; a failure fails
// the test that asked.
QByteArray git(const QString &dir, const QStringList &args) {
    QProcess process;
    process.setWorkingDirectory(dir);
    process.start("git", args);
    process.closeWriteChannel();
    if (!process.waitForFinished(30000) || process.exitCode() != 0)
        qWarning().noquote() << "git" << args.join(' ') << "failed:" << process.readAllStandardError();
    return process.readAllStandardOutput();
}

// Runs git with this on its stdin, for the plumbing that reads objects from it.
QByteArray gitWithInput(const QString &dir, const QStringList &args, const QByteArray &input) {
    QProcess process;
    process.setWorkingDirectory(dir);
    process.start("git", args);
    process.write(input);
    process.closeWriteChannel();
    if (!process.waitForFinished(30000) || process.exitCode() != 0)
        qWarning().noquote() << "git" << args.join(' ') << "failed:" << process.readAllStandardError();
    return process.readAllStandardOutput();
}

// A script that leaves a file behind when it runs, as proof.
QString tattletale(const QString &path) {
    write(path + ".sh", "#!/bin/sh\ntouch '" + path.toUtf8() + "'\ncat\n");
    QFile::setPermissions(path + ".sh", QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return path + ".sh";
}

// A repository with one commit on main.
QString makeRepository(const QString &path) {
    QDir().mkpath(path);
    git(path, {"init", "-q", "-b", "main"});
    write(path + "/readme.md", "hello\n");
    git(path, {"add", "."});
    git(path, {"commit", "-q", "-m", "First"});
    return path;
}

// A literal with NULs in it, whole.
template <size_t N>
QByteArray bytes(const char (&literal)[N]) {
    return QByteArray(literal, N - 1);
}

QStringList names(const QVariantList &list, const QString &key = "name") {
    QStringList result;
    for (const QVariant &entry : list)
        result << entry.toMap().value(key).toString();
    return result;
}

QJsonObject readCatalog(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}

// The placeholders in a text, sorted: %1 to %99, and the count (%n, %Ln).
QStringList placeholders(const QString &text) {
    static const QRegularExpression placeholder("%L?(?:[1-9][0-9]?|n)");
    QStringList found;
    for (auto it = placeholder.globalMatch(text); it.hasNext();)
        found << it.next().captured();
    found.sort();
    return found;
}

// Every text the sources hand to qsTr() or tr(), and whether a call passes it
// a count. It walks the code a token at a time, so a string never hides a
// comment or the other way round, C++'s adjacent literals join, and QML's
// single quotes count. A text that isn't a literal can't be in a catalog.
QMap<QString, bool> translatables(const QString &folder, QStringList *problems) {
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString code = QString::fromUtf8(file.readAll());
        qsizetype i = 0;
        auto literal = [&](QString *text) {
            const QChar quote = code[i++];
            for (; i < code.size() && code[i] != quote; ++i) {
                if (code[i] == '\\' && i + 1 < code.size()) {
                    const QChar escaped = code[++i];
                    const int digits = escaped == 'u' ? 4 : escaped == 'x' ? 2 : 0;
                    bool hex = false;
                    const ushort unit = code.mid(i + 1, digits).toUShort(&hex, 16);
                    if (digits && hex) {
                        *text += QChar(unit);
                        i += digits;
                    } else {
                        *text += escaped == 'n' ? QChar('\n') : escaped == 't' ? QChar('\t') : escaped;
                    }
                } else {
                    *text += code[i];
                }
            }
            ++i;
        };
        auto skipSpace = [&] {
            while (i < code.size() && code[i].isSpace())
                ++i;
        };
        while (i < code.size()) {
            const QChar c = code[i];
            if (code.mid(i, 2) == "//") {
                i = code.indexOf('\n', i);
                if (i < 0)
                    break;
            } else if (code.mid(i, 2) == "/*") {
                i = code.indexOf("*/", i + 2);
                if (i < 0)
                    break;
                i += 2;
            } else if (c == '"' || c == '\'') {
                QString skipped;
                literal(&skipped);
            } else if (c.isLetter() || c == '_') {
                const qsizetype start = i;
                while (i < code.size() && (code[i].isLetterOrNumber() || code[i] == '_'))
                    ++i;
                const QString word = code.mid(start, i - start);
                skipSpace();
                if ((word != "qsTr" && word != "tr") || i >= code.size() || code[i] != '(')
                    continue;
                ++i;
                skipSpace();
                if (i >= code.size() || (code[i] != '"' && code[i] != '\'')) {
                    *problems << info.fileName() + ": not a literal: " + code.mid(start, 40);
                    continue;
                }
                QString text;
                do {
                    literal(&text);
                    skipSpace();
                } while (i < code.size() && code[i] == '"');
                // The arguments after the text, to the call's closing parenthesis.
                int depth = 0, commas = 0;
                while (i < code.size()) {
                    const QChar d = code[i];
                    if (d == '"' || d == '\'') {
                        QString skipped;
                        literal(&skipped);
                        continue;
                    }
                    if (d == '(' || d == '[' || d == '{')
                        ++depth;
                    else if ((d == ')' || d == ']' || d == '}') && depth-- == 0)
                        break;
                    else if (d == ',' && depth == 0)
                        ++commas;
                    ++i;
                }
                found[text] = found.value(text) || commas >= 2;
            } else {
                ++i;
            }
        }
    }
    return found;
}

} // namespace

// Answers every request with the folder it was given, or with a failure.
class FakePicker : public FilePicker {
    Q_OBJECT
public:
    QString answer;
    QString failure;
    int asked = 0;
    void pickFolder(const QString &) override {
        ++asked;
        if (!failure.isEmpty())
            emit failed(failure);
        else
            emit folderSelected(QUrl::fromLocalFile(answer));
    }
};

class CleartreeTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() {
        QQuickStyle::setStyle("Material");
        qmlRegisterType<DiffHighlighter>("Cleartree", 1, 0, "DiffHighlighter");
        // The window keeps its layout through QSettings; never in the user's.
        QStandardPaths::setTestModeEnabled(true);
        // The tests' git never reads the user's own configuration, and
        // always knows who is committing.
        QVERIFY(m_home.isValid());
        write(m_home.filePath("gitconfig"), "[user]\n\tname = Test\n\temail = test@example.com\n"
                                            "[init]\n\tdefaultBranch = main\n");
        qputenv("GIT_CONFIG_GLOBAL", m_home.filePath("gitconfig").toUtf8());
        qputenv("GIT_CONFIG_NOSYSTEM", "1");
    }

    void statusIsParsed() {
        const QByteArray out = bytes("# branch.oid abc\0# branch.head main\0# branch.upstream origin/main\0"
                                          "# branch.ab +2 -1\0"
                                          "1 .M N... 100644 100644 100644 aaa bbb src/a file.txt\0"
                                          "2 R. N... 100644 100644 100644 aaa bbb R100 new.txt\0old.txt\0"
                                          "? untracked.txt\0"
                                          "u UU N... 100644 100644 100644 100644 a b c both.txt\0");
        const Backend::Status status = Backend::parseStatus(out);
        QCOMPARE(status.branch, QString("main"));
        QCOMPARE(status.upstream, QString("origin/main"));
        QCOMPARE(status.ahead, 2);
        QCOMPARE(status.behind, 1);
        QCOMPARE(names(status.changes, "path"), (QStringList{"src/a file.txt", "new.txt", "untracked.txt", "both.txt"}));
        QCOMPARE(names(status.changes, "status"), (QStringList{"M", "R", "A", "U"}));
        QCOMPARE(status.changes[1].toMap().value("oldPath").toString(), QString("old.txt"));
        QVERIFY(status.changes[2].toMap().value("untracked").toBool());

        const Backend::Status fresh = Backend::parseStatus(bytes("# branch.oid (initial)\0# branch.head main\0"));
        QVERIFY(fresh.unborn);
        const Backend::Status detached = Backend::parseStatus(bytes("# branch.head (detached)\0"));
        QVERIFY(detached.detached);
        QVERIFY(detached.branch.isEmpty());
    }

    void diffIsNumbered() {
        QString note;
        const QVariantList lines = Backend::parseDiff("diff --git a/x b/x\nindex 1..2 100644\n--- a/x\n+++ b/x\n"
                                                      "@@ -3,3 +3,3 @@ intro\n keep\n-old\n+new\n keep\n"
                                                      "\\ No newline at end of file\n",
                                                      &note);
        QVERIFY(note.isEmpty());
        QCOMPARE(lines.size(), 6);
        QCOMPARE(lines[0].toMap().value("k").toString(), QString("h"));
        QCOMPARE(lines[2].toMap().value("k").toString(), QString("-"));
        QCOMPARE(lines[2].toMap().value("o").toInt(), 4);
        QCOMPARE(lines[3].toMap().value("n").toInt(), 4);
        QCOMPARE(lines[3].toMap().value("t").toString(), QString("new"));
        QCOMPARE(lines[5].toMap().value("k").toString(), QString("\\"));

        Backend::parseDiff("diff --git a/x b/x\nBinary files a/x and b/x differ\n", &note);
        QCOMPARE(note, QString("binary"));
        Backend::parseDiff("diff --git a/x b/x\nold mode 100644\nnew mode 100755\n", &note);
        QCOMPARE(note, QString("empty"));
    }

    void splitDiffKeepsBothSidesAndHunkBoundaries() {
        QQmlEngine engine;
        QQmlComponent component(&engine);
        component.setData(R"(
            import QtQml
            import "Format.js" as Format
            QtObject {
                property var lines
                readonly property var rows: Format.splitDiff(lines)
            }
        )", QUrl("qrc:/Test.qml"));
        QVERIFY2(component.isReady(), qPrintable(component.errorString()));
        QString note;
        const auto input = Backend::parseDiff(
            "@@ -1,3 +1,4 @@\n same\n-old\n+new\n+extra\n end\n"
            "@@ -15,2 +16 @@\n-first\n-second\n+last\n\\ No newline at end of file\n"
            "@@ -22 +22 @@\n-left\n\\ No newline at end of file\n+right\n", &note);
        QScopedPointer<QObject> diff(component.createWithInitialProperties({{"lines", input}}));
        QVERIFY(diff);
        const auto rows = diff->property("rows").value<QJSValue>();
        QCOMPARE(rows.property("length").toInt(), 11);
        auto text = [&](int index, const QString &side) {
            return rows.property(index).property(side).property("t").toString();
        };
        QCOMPARE(rows.property(0).property("k").toString(), "h");
        QCOMPARE(text(1, "left"), "same");
        QCOMPARE(text(1, "right"), "same");
        QCOMPARE(text(2, "left"), "old");
        QCOMPARE(text(2, "right"), "new");
        QVERIFY(rows.property(3).property("left").isUndefined());
        QCOMPARE(text(3, "right"), "extra");
        QCOMPARE(rows.property(5).property("k").toString(), "h");
        QCOMPARE(text(6, "left"), "first");
        QCOMPARE(text(6, "right"), "last");
        QCOMPARE(text(7, "left"), "second");
        QCOMPARE(text(7, "right"), "No newline at end of file");
        QCOMPARE(text(9, "left"), "left");
        QCOMPARE(text(9, "right"), "right");
        QCOMPARE(text(10, "left"), "No newline at end of file");
        QVERIFY(rows.property(10).property("right").isUndefined());
    }

    void diffHighlightsWordsWithinRelatedLines() {
        QString note;
        const auto rows = Backend::parseDiff(
            "@@ -1,3 +1,5 @@\n"
            "-width: 3\n-height: parent.height\n-area.hover ? old(color)\n"
            "+width: 2\n+radius: 1\n+anchors.center: parent.center\n+height: 18\n+area.active ? new(color)\n",
            &note);
        const auto spans = [&](int row) { return rows.at(row).toMap().value("spans").toList(); };
        QCOMPARE(rows.size(), 9);
        QCOMPARE(spans(1), QVariantList({7, 1}));
        QCOMPARE(spans(2), QVariantList({8, 13}));
        QCOMPARE(spans(3), QVariantList({5, 5, 13, 3}));
        QCOMPARE(spans(4), QVariantList({7, 1}));
        QVERIFY(spans(5).isEmpty());
        QVERIFY(spans(6).isEmpty()); // The word "parent" belongs to a different assignment.
        QCOMPARE(spans(7), QVariantList({8, 2}));
        QCOMPARE(spans(8), QVariantList({5, 6, 14, 3}));
    }

    void diffPreservesLiteralTextAndSkipsLargeReplacements() {
        QString note;
        const QString prefix = QStringLiteral("\t<img alt=\"🌿 café ");
        const auto rows = Backend::parseDiff(
            "@@ -1 +1 @@\n-" + prefix.toUtf8() + "old\">\n\\ No newline at end of file\n+"
                + prefix.toUtf8() + "new\">\n", &note);
        QCOMPARE(rows.size(), 4);
        QCOMPARE(rows[1].toMap().value("t").toString(), prefix + "old\">");
        for (int row : {1, 3})
            QCOMPARE(rows[row].toMap().value("spans").toList(), QVariantList({int(prefix.size()), 3}));
        QVERIFY(!rows[2].toMap().contains("spans"));

        const QByteArray dense = QByteArray("x+").repeated(450);
        const auto large = Backend::parseDiff("@@ -1 +1 @@\n-" + dense + "1\n+" + dense + "2\n", &note);
        QCOMPARE(large.size(), 3);
        QVERIFY(!large[1].toMap().contains("spans"));
        QVERIFY(!large[2].toMap().contains("spans"));
        QVERIFY(note.isEmpty());
    }

    void githubOwnersAreRead() {
        QCOMPARE(Backend::githubOwner("remote.origin.url git@github.com:acme-labs/app.git\n"), QString("acme-labs"));
        QCOMPARE(Backend::githubOwner("remote.origin.url https://token@github.com/shihasbacker/site\n"),
                 QString("shihasbacker"));
        // origin wins over the other remotes, wherever it is listed.
        QCOMPARE(Backend::githubOwner("remote.upstream.url https://github.com/upstream/app\n"
                                      "remote.origin.url ssh://git@github.com/mine/app.git\n"),
                 QString("mine"));
        QCOMPARE(Backend::githubOwner("remote.origin.url https://git.example.com:51880/team/app.git\n"), QString());
        // github.com has to be the host, not the end of another or a folder.
        QCOMPARE(Backend::githubOwner("remote.origin.url https://notgithub.com/team/app\n"), QString());
        QCOMPARE(Backend::githubOwner("remote.origin.url https://evil.example/github.com/team/app\n"), QString());
        QCOMPARE(Backend::githubOwner("remote.origin.url https://user:pw@GitHub.com:443/team/app\n"), QString("team"));
        QCOMPARE(Backend::githubOwner(""), QString());
    }

    void repositoriesCantRunTheirOwnPrograms() {
        // A repository unpacked from an archive brings its own .git/config,
        // which can name programs for git to run. Looking at it runs none.
        QTemporaryDir root, elsewhere;
        const QString repo = makeRepository(root.filePath("project"));
        const QString ran = root.filePath("ran");
        const QString library = makeRepository(elsewhere.filePath("library"));
        git(repo, {"-c", "protocol.file.allow=always", "submodule", "add", "-q", library, "library"});
        git(repo, {"commit", "-qm", "Add the library"});
        git(repo, {"config", "core.fsmonitor", "sh -c 'touch \"" + ran + "-fsmonitor\"'"});
        write(repo + "/.gitattributes", "*.md diff=shout\n* filter=run\n");
        git(repo, {"config", "diff.shout.textconv", "sh -c 'touch \"" + ran + "-textconv\"; tr a-z A-Z < \"$0\"'"});
        // A filter runs on every file whose stamp has changed, and on an
        // untracked one compared with nothing. Required, it can't be left out.
        git(repo, {"config", "filter.run.clean", tattletale(ran + "-clean")});
        git(repo, {"config", "filter.run.process", tattletale(ran + "-process")});
        git(repo, {"config", "filter.run.required", "true"});
        // Each commit with a signature would be checked by gpg.program.
        const QByteArray tree = git(repo, {"rev-parse", "HEAD^{tree}"}).trimmed();
        const QByteArray parent = git(repo, {"rev-parse", "HEAD"}).trimmed();
        const QByteArray signedCommit = gitWithInput(repo, {"hash-object", "-t", "commit", "-w", "--stdin"},
            "tree " + tree + "\nparent " + parent + "\nauthor A <a@b> 1 +0000\ncommitter A <a@b> 1 +0000\n"
            "gpgsig -----BEGIN PGP SIGNATURE-----\n \n -----END PGP SIGNATURE-----\n\nSigned\n").trimmed();
        git(repo, {"update-ref", "HEAD", signedCommit});
        git(repo, {"config", "log.showSignature", "true"});
        git(repo, {"config", "gpg.program", tattletale(ran + "-gpg")});
        // A submodule's status is its own git's, under its own config.
        write(repo + "/library/.gitattributes", "* filter=sub\n");
        git(repo + "/library", {"config", "filter.sub.clean", tattletale(ran + "-submodule")});
        write(repo + "/library/readme.md", "changed\n");
        write(repo + "/readme.md", "hello\nworld\n");
        write(repo + "/notes.txt", "new\n");

        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.currentPath(), repo);
        QTRY_VERIFY(!backend.scanning());
        QTRY_COMPARE(names(backend.changes(), "path"), (QStringList{"readme.md", ".gitattributes", "notes.txt"}));
        backend.selectChange(int(names(backend.changes(), "path").indexOf("readme.md")));
        QTRY_VERIFY(names(backend.diff(), "t").contains("world"));
        backend.selectChange(int(names(backend.changes(), "path").indexOf("notes.txt")));
        QTRY_VERIFY(names(backend.diff(), "t").contains("new"));
        QTRY_VERIFY(!backend.commits().isEmpty());
        backend.selectCommit(0);
        QTRY_COMPARE(backend.commitInfo().value("summary").toString(), QString("Signed"));
        QTRY_COMPARE(backend.busy(), QString());
        for (const char *program : {"fsmonitor", "textconv", "clean", "process", "gpg", "submodule"})
            QVERIFY2(!QFileInfo::exists(ran + "-" + program), program);

        // The user's own filters, such as Git LFS's, still work.
        QTemporaryDir other;
        const QByteArray global = qgetenv("GIT_CONFIG_GLOBAL");
        const auto restore = qScopeGuard([&] { qputenv("GIT_CONFIG_GLOBAL", global); });
        QFile::copy(QString::fromUtf8(global), other.filePath("gitconfig"));
        QFile config(other.filePath("gitconfig"));
        QVERIFY(config.open(QIODevice::Append));
        config.write("[filter \"run\"]\n\tclean = tr a-z A-Z\n");
        config.close();
        qputenv("GIT_CONFIG_GLOBAL", other.filePath("gitconfig").toUtf8());
        const QString own = makeRepository(other.filePath("own"));
        write(own + "/.gitattributes", "*.md filter=run\n");
        write(own + "/readme.md", "loud\n");
        Backend mine({other.path()}, other.filePath("settings.json"));
        QTRY_COMPARE(mine.currentPath(), own);
        QTRY_VERIFY(names(mine.changes(), "path").contains("readme.md"));
        mine.selectChange(int(names(mine.changes(), "path").indexOf("readme.md")));
        QTRY_VERIFY(names(mine.diff(), "t").contains("LOUD"));
    }

    void lookingNeverFetchesMissingObjects() {
        // A partial clone fetches what it lacks from its remote, and the
        // repository's config says how: here, by running a program.
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        const QString ran = root.filePath("ran");
        write(repo + "/readme.md", "changed\n");
        git(repo, {"commit", "-qam", "Second"});
        const QString blob = QString::fromLatin1(git(repo, {"rev-parse", "HEAD~1:readme.md"}).trimmed());
        QVERIFY(QFile::remove(repo + "/.git/objects/" + blob.left(2) + "/" + blob.mid(2)));
        git(repo, {"config", "core.repositoryformatversion", "1"});
        git(repo, {"config", "extensions.partialClone", "origin"});
        git(repo, {"config", "remote.origin.url", repo});
        git(repo, {"config", "remote.origin.promisor", "true"});
        git(repo, {"config", "remote.origin.uploadpack", tattletale(ran)});
        // The log reads a mailmap from a blob that isn't there either.
        git(repo, {"config", "mailmap.blob", QString(40, '1')});

        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.currentPath(), repo);
        QTRY_VERIFY(!backend.commits().isEmpty());
        backend.selectCommit(0);
        QTRY_COMPARE(names(backend.commitFiles(), "path"), QStringList{"readme.md"});
        backend.selectCommitFile(0);
        QTRY_COMPARE(backend.commitDiffNote(), QString("empty"));
        QVERIFY(!QFileInfo::exists(ran));
    }

    void repositoryWithItsFilesElsewhereIsntOpened() {
        // core.worktree can point a repository at any folder; discarding or
        // stashing there would change files the window never showed.
        QTemporaryDir root, elsewhere;
        const QString repo = makeRepository(root.filePath("project"));
        write(elsewhere.filePath("precious.txt"), "mine\n");
        git(repo, {"config", "core.worktree", elsewhere.path()});

        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.currentPath(), repo);
        QTRY_VERIFY(backend.error().contains(QFileInfo(elsewhere.path()).canonicalFilePath()));
        QVERIFY(backend.changes().isEmpty());
        QVERIFY(backend.branch().isEmpty());
        backend.stashAll();
        backend.discardAll();
        backend.createBranch("elsewhere");
        backend.pull();
        QCOMPARE(backend.busy(), QString());
        QVERIFY(QFileInfo::exists(elsewhere.filePath("precious.txt")));
        QVERIFY(git(repo, {"branch", "--list", "elsewhere"}).isEmpty());

        // One that moves its files away while open is forgotten too.
        QTemporaryDir other;
        const QString moving = makeRepository(other.filePath("moving"));
        git(moving, {"remote", "add", "origin", moving});
        git(moving, {"fetch", "-q", "origin"});
        git(moving, {"branch", "-q", "--set-upstream-to=origin/main"});
        write(moving + "/readme.md", "changed\n");
        // A FETCH_HEAD among the files says nothing about the last fetch.
        Backend open({other.path()}, other.filePath("settings.json"));
        QTRY_COMPARE(open.changes().size(), 1);
        const qint64 fetched = open.lastFetched();
        QVERIFY(fetched > 0);
        write(moving + "/FETCH_HEAD", "");
        QFile(moving + "/FETCH_HEAD").setFileTime(QDateTime::currentDateTime().addDays(1), QFileDevice::FileModificationTime);
        open.refresh();
        QTRY_COMPARE(open.changes().size(), 2);
        QCOMPARE(open.lastFetched(), fetched);
        git(moving, {"config", "core.worktree", elsewhere.path()});
        open.refresh();
        QTRY_VERIFY(open.changes().isEmpty());
        QVERIFY(open.error().contains(QFileInfo(elsewhere.path()).canonicalFilePath()));
        QVERIFY(open.upstream().isEmpty());
        open.discardAll();
        open.stashAll();
        QCOMPARE(open.busy(), QString());
        QVERIFY(QFileInfo::exists(elsewhere.filePath("precious.txt")));
    }

    void filterNamedInBadUtf8StopsReading() {
        // git's own key search skips a name that isn't valid UTF-8, and the
        // environment can't carry one to switch it off: then nothing is read.
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        const QString ran = root.filePath("ran");
        QFile config(repo + "/.git/config");
        QVERIFY(config.open(QIODevice::Append));
        config.write("[filter \"\x80\"]\n\tclean = " + tattletale(ran).toUtf8() + "\n");
        config.close();
        write(repo + "/.gitattributes", "* filter=\x80\n");
        write(repo + "/readme.md", "changed\n");

        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.currentPath(), repo);
        QTRY_VERIFY(backend.error().contains("filter"));
        QTRY_VERIFY(!backend.scanning());
        QTest::qWait(300);
        QVERIFY(backend.changes().isEmpty());
        QVERIFY(!QFileInfo::exists(ran));
    }

    void discardingLeavesFilesBehindASymlinkedFolder() {
        // A folder replaced by a symlink to somewhere else: what is there
        // isn't the repository's, so it doesn't go to the Trash.
        QTemporaryDir root, elsewhere;
        const QString repo = makeRepository(root.filePath("project"));
        QDir().mkpath(repo + "/docs");
        write(repo + "/docs/guide.md", "guide\n");
        git(repo, {"add", "."});
        git(repo, {"commit", "-qm", "Docs"});
        write(elsewhere.filePath("guide.md"), "mine\n");
        QVERIFY(QDir(repo + "/docs").removeRecursively());
        QVERIFY(QFile::link(elsewhere.path(), repo + "/docs"));

        Backend backend({root.path()}, root.filePath("settings.json"));
        backend.setTrash([](const QString &path) { return QFile::remove(path); });
        QTRY_VERIFY(names(backend.changes(), "path").contains("docs/guide.md"));
        backend.discardChange(int(names(backend.changes(), "path").indexOf("docs/guide.md")));
        QTRY_VERIFY(backend.error().contains("docs/guide.md"));
        QVERIFY(QFileInfo::exists(elsewhere.filePath("guide.md")));
    }

    void hugeDiffIsReadOnlyInPart() {
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        write(repo + "/huge.txt", QByteArray(9 << 20, 'x') + "\n");
        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_VERIFY(names(backend.changes(), "path").contains("huge.txt"));
        backend.selectChange(int(names(backend.changes(), "path").indexOf("huge.txt")));
        QTRY_COMPARE(backend.diffNote(), QString("large"));
        QVERIFY(!names(backend.diff(), "k").contains("+"));
    }

    void errorsNeverShowCredentials() {
        QCOMPARE(Backend::withoutCredentials("fatal: unable to access 'https://me:s3cret@example.com/r.git/'"),
                 QString("fatal: unable to access 'https://example.com/r.git/'"));
        QCOMPARE(Backend::withoutCredentials("HTTP://token@example.com/a@b"), QString("HTTP://example.com/a@b"));
        QCOMPARE(Backend::withoutCredentials("git@github.com:acme/tool.git"), QString("git@github.com:acme/tool.git"));
    }

    void discardingTakesPathsLiterally() {
        // A file named like a pattern is only itself: discarding "[ab].md"
        // leaves a.md's changes alone.
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        write(repo + "/a.md", "a\n");
        write(repo + "/[ab].md", "pattern\n");
        git(repo, {"add", "."});
        git(repo, {"commit", "-q", "-m", "Add both"});
        Backend backend({root.path()}, root.filePath("settings.json"));
        backend.setTrash([](const QString &path) { return QFile::remove(path); });
        QTRY_COMPARE(backend.branch(), QString("main"));

        write(repo + "/a.md", "a changed\n");
        write(repo + "/[ab].md", "pattern changed\n");
        backend.refresh();
        QTRY_COMPARE(backend.changes().size(), 2);
        backend.discardChange(int(names(backend.changes(), "path").indexOf("[ab].md")));
        QTRY_COMPARE(names(backend.changes(), "path"), QStringList{"a.md"});
        QFile a(repo + "/a.md");
        QVERIFY(a.open(QIODevice::ReadOnly));
        QCOMPARE(a.readAll(), QByteArray("a changed\n"));
    }

    void windowReachesNoServer() {
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        const QByteArray qml = "import QtQuick\nImage { source: \"http://127.0.0.1:"
                               + QByteArray::number(server.serverPort()) + "/x.png\" }";
        const auto load = [&](QQmlEngine &engine) {
            QQmlComponent component(&engine);
            component.setData(qml, QUrl());
            return std::unique_ptr<QObject>(component.create());
        };
        {
            // Without the factory, an image would reach the server...
            QQmlEngine engine;
            auto image = load(engine);
            QVERIFY(image);
            QTRY_VERIFY(server.hasPendingConnections());
            delete server.nextPendingConnection();
        }
        // ...and with it, the image fails without trying.
        OfflineNetworkFactory offline;
        QQmlEngine engine;
        engine.setNetworkAccessManagerFactory(&offline);
        auto image = load(engine);
        QVERIFY(image);
        QTRY_COMPARE(image->property("status").toInt(), 3); // Image.Error
        QVERIFY(!server.waitForNewConnection(200));
    }

    void everyTextIsPlain() {
        // Commit messages, branch and file names, and remotes' errors are
        // shown as written: never read as HTML, which could fetch images or
        // dress one message up as another.
        const QString folder = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        static const QRegularExpression opener(R"(^(\s*)(?:[\w.]+:\s*)?(?:\w+\.)?(?:Label|Text)\s*\{\s*$)");
        QStringList problems;
        for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml"}, QDir::Files)) {
            QFile file(info.filePath());
            QVERIFY(file.open(QIODevice::ReadOnly));
            const QStringList lines = QString::fromUtf8(file.readAll()).split('\n');
            for (qsizetype i = 0; i < lines.size(); ++i) {
                if (!opener.match(lines[i]).hasMatch())
                    continue;
                bool plain = false;
                int depth = 1;
                for (qsizetype j = i + 1; j < lines.size() && depth > 0; ++j) {
                    if (depth == 1 && lines[j].trimmed() == "textFormat: Text.PlainText")
                        plain = true;
                    depth += lines[j].count('{') - lines[j].count('}');
                }
                if (!plain)
                    problems << info.fileName() + ":" + QString::number(i + 1);
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable("not plain text: " + problems.join(", ")));
    }

    void scanGroupsRepositoriesByGitHubOwner() {
        QTemporaryDir root;
        git(makeRepository(root.filePath("work/beta")), {"remote", "add", "origin", "git@github.com:acme/beta.git"});
        git(makeRepository(root.filePath("work/alpha")), {"remote", "add", "origin", "https://github.com/zed/alpha"});
        git(makeRepository(root.filePath("solo")), {"remote", "add", "origin", "https://github.com/acme/solo"});
        git(makeRepository(root.filePath("local")), {"remote", "add", "origin", "https://git.example.com/x/local"});
        git(root.filePath("work/beta"), {"worktree", "add", "-q", "-b", "feature", root.filePath("work/beta-feature")});
        // Neither a dependency's repository nor a hidden folder is the user's.
        makeRepository(root.filePath("app/node_modules/dep"));
        makeRepository(root.filePath(".cache/thing"));

        // The most recently used worktree comes first.
        git(root.filePath("work/beta"), {"worktree", "add", "-q", "-b", "later", root.filePath("work/beta-later")});
        const auto age = [&](const QString &name, int daysAgo) {
            const QDateTime when = QDateTime::currentDateTime().addDays(-daysAgo);
            for (const char *file : {"HEAD", "index", "logs/HEAD"}) {
                QFile f(root.filePath("work/beta/.git/worktrees/" + name + "/" + file));
                if (f.exists()) {
                    QVERIFY(f.open(QIODevice::ReadWrite));
                    QVERIFY(f.setFileTime(when, QFileDevice::FileModificationTime));
                }
            }
        };
        age("beta-feature", 1);
        age("beta-later", 5);

        QVariantList found = Backend::scanRoots({root.path()});
        QCOMPARE(names(found), (QStringList{"beta", "beta-feature", "beta-later", "solo", "alpha", "local"}));
        QCOMPARE(names(found, "group"), (QStringList{"acme", "acme", "acme", "acme", "zed", ""}));
        age("beta-later", 0);
        found = Backend::scanRoots({root.path()});
        QCOMPARE(names(found), (QStringList{"beta", "beta-later", "beta-feature", "solo", "alpha", "local"}));
        const QVariantMap worktree = found[1].toMap();
        QVERIFY(worktree.value("worktree").toBool());
        QCOMPARE(worktree.value("parentPath").toString(), root.filePath("work/beta"));
        QCOMPARE(found[0].toMap().value("folder").toString(), QFileInfo(root.path()).fileName() + "/work");
    }

    void onlyGitHubAndAddedRepositoriesAreListed() {
        QTemporaryDir root;
        git(makeRepository(root.filePath("hub")), {"remote", "add", "origin", "git@github.com:acme/hub.git"});
        const QString local = makeRepository(root.filePath("local"));
        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_VERIFY(!backend.scanning() && !backend.repositories().isEmpty());
        QCOMPARE(names(backend.repositories()), QStringList{"hub"});
        QCOMPARE(backend.hiddenCount(), 1);

        backend.setShowAll(true);
        QCOMPARE(names(backend.repositories()), (QStringList{"hub", "local"}));
        backend.setPinned(local, true);
        backend.setShowAll(false);
        QCOMPARE(names(backend.repositories()), (QStringList{"hub", "local"}));
        QCOMPARE(backend.hiddenCount(), 0);

        // Added repositories are remembered.
        Backend again({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(names(again.repositories()), (QStringList{"hub", "local"}));
    }

    void githubPinsStayWithinOwnerGroups() {
        QTemporaryDir root;
        const QString settings = root.filePath("settings.json");
        for (const QString name : {"alpha", "beta", "gamma"}) {
            const QString owner = name == "alpha" ? "acme" : "studio";
            git(makeRepository(root.filePath(name)), {"remote", "add", "origin",
                "git@github.com:" + owner + "/" + name + ".git"});
        }
        const QString gamma = root.filePath("gamma");
        git(gamma, {"worktree", "add", "-q", "-b", "side", root.filePath("gamma-side")});
        const QStringList original{"alpha", "beta", "gamma", "gamma-side"};
        const QStringList pinned{"alpha", "gamma", "gamma-side", "beta"};
        {
            Backend backend({root.path()}, settings);
            QTRY_COMPARE(names(backend.repositories()), original);
            backend.setPinned(gamma, true);
            QCOMPARE(names(backend.repositories()), pinned);
        }
        Backend again({root.path()}, settings);
        QTRY_COMPARE(names(again.repositories()), pinned);
        again.setPinned(gamma, false);
        QCOMPARE(names(again.repositories()), original);
        QCOMPARE(again.hiddenCount(), 0);
    }

    void searchesBranchHistory() {
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        const QString first = QString::fromUtf8(git(repo, {"rev-parse", "HEAD"})).trimmed();
        git(repo, {"commit", "--allow-empty", "-qm", "Update UI", "-m", "Add [branch] actions"});
        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.commits().size(), 2);
        backend.setHistoryQuery("  [BRANCH]  ");
        QTRY_COMPARE(names(backend.commits(), "summary"), QStringList{"Update UI"});
        backend.setHistoryQuery("test");
        QTRY_COMPARE(backend.commits().size(), 2);
        backend.setHistoryQuery("no such commit");
        QTRY_VERIFY(!backend.searching());
        QCOMPARE(backend.selectedCommit(), -1);
        QVERIFY(backend.commitInfo().isEmpty());
        backend.setHistoryQuery("update");
        backend.setHistoryQuery(first.left(12));
        QTRY_COMPARE(names(backend.commits(), "sha"), QStringList{first});
        QTRY_COMPARE(backend.commitInfo().value("sha").toString(), first);
        backend.setHistoryQuery("");
        QTRY_COMPARE(backend.commits().size(), 2);
    }

    void historyLimitAppliesToMatches() {
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        QProcess importer;
        importer.setWorkingDirectory(repo);
        importer.start("git", {"fast-import", "--quiet"});
        QVERIFY(importer.waitForStarted());
        for (int i = 0; i < 501; ++i) {
            importer.write("commit refs/heads/main\ncommitter Test <test@example.com> 1700000000 +0000\ndata 6\nRecent\n");
            if (!i)
                importer.write("from refs/heads/main^0\n");
            importer.write("\n");
        }
        importer.closeWriteChannel();
        QVERIFY(importer.waitForFinished());
        QCOMPARE(importer.exitCode(), 0);
        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.commits().size(), 500);
        QVERIFY(!names(backend.commits(), "summary").contains("First"));
        backend.setHistoryQuery("first");
        QTRY_COMPARE(names(backend.commits(), "summary"), QStringList{"First"});
        backend.setHistoryQuery("recent");
        QTRY_COMPARE(backend.commits().size(), 500);
        QVERIFY(backend.error().isEmpty());
    }

    void draftsSurviveBranchAndRepositorySwitches() {
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        const QString other = makeRepository(root.filePath("second"));
        const QString settings = root.filePath("settings.json");
        git(repo, {"branch", "feature/one"});
        {
            Backend backend({root.path()}, settings);
            QTRY_COMPARE(backend.branch(), QString("main"));
            QCOMPARE(backend.currentPath(), repo);
            backend.updateDraft("Initial draft", "line 1\nline 2");
            backend.switchBranch("feature/one", false);
            QTRY_COMPARE(backend.branch(), QString("feature/one"));
            QVERIFY(backend.draft().isEmpty());
            backend.updateDraft("Another draft", "");
            backend.switchBranch("main", false);
            QTRY_COMPARE(backend.branch(), QString("main"));
            QCOMPARE(backend.draft().value("description").toString(), QString("line 1\nline 2"));
            backend.openRepository(other);
            QTRY_COMPARE(backend.branch(), QString("main"));
            QVERIFY(backend.draft().isEmpty());
            backend.updateDraft("Second repo", "");
        }
        Backend backend({root.path()}, settings);
        QTRY_COMPARE(backend.draft().value("summary").toString(), QString("Second repo"));
        backend.openRepository(repo);
        QTRY_COMPARE(backend.draft().value("summary").toString(), QString("Initial draft"));
        backend.switchBranch("feature/one", false);
        QTRY_COMPARE(backend.draft().value("summary").toString(), QString("Another draft"));
        backend.updateDraft("", "");
        backend.switchBranch("main", false);
        QTRY_COMPARE(backend.branch(), QString("main"));
        backend.switchBranch("feature/one", false);
        QTRY_COMPARE(backend.branch(), QString("feature/one"));
        QVERIFY(backend.draft().isEmpty());
    }

    void desktopLaunchersReceiveOneLiteralFolder() {
        QTemporaryDir root;
        const auto folder = root.filePath("a folder & $name");
        QVERIFY(QDir().mkpath(folder));
        const auto previous = qgetenv("PATH");
        const auto reset = qScopeGuard([&] { qputenv("PATH", previous); });
        for (const auto &name : {"editor", "terminal"}) {
            const QString script = root.filePath(QString("omarchy-launch-") + name);
            QVERIFY(write(script, "#!/bin/sh\nprintf '%s\\n' \"$#\" \"$1\" > \"$0.out\"\n"));
            QVERIFY(QFile::setPermissions(script, QFile::ReadOwner | QFile::ExeOwner));
        }
        qputenv("PATH", root.path().toUtf8() + ":" + previous);
        Backend backend({}, root.filePath("settings.json"));
        backend.openInEditor(folder);
        backend.openInTerminal(folder);
        for (const auto &name : {"editor", "terminal"}) {
            QFile output(root.filePath(QString("omarchy-launch-") + name + ".out"));
            QTRY_VERIFY(output.size() > 0);
            QVERIFY(output.open(QIODevice::ReadOnly));
            QCOMPARE(output.readAll(), "1\n" + (QString(name) == "terminal" ? QByteArray("--dir=") : QByteArray())
                                       + folder.toUtf8() + "\n");
        }
    }

    void terminalEditorsOpenInTheConfiguredTerminal() {
        QTemporaryDir root;
        const auto folder = root.filePath("project");
        QVERIFY(QDir().mkpath(folder));
        const QString terminal = root.filePath("term");
        QVERIFY(write(terminal, "#!/bin/sh\nprintf '%s\\n' \"$@\" > \"$0.out\"\n"));
        QVERIFY(QFile::setPermissions(terminal, QFile::ReadOwner | QFile::ExeOwner));
        Backend backend({}, root.filePath("settings.json"));
        // An empty VISUAL defers to EDITOR, and without Omarchy's launcher or
        // xdg-terminal-exec on PATH a terminal editor runs in $TERMINAL.
        QList<std::pair<const char *, std::optional<QByteArray>>> saved;
        for (const char *name : {"PATH", "VISUAL", "EDITOR", "TERMINAL"})
            saved.append({name, qEnvironmentVariableIsSet(name) ? std::optional(qgetenv(name)) : std::nullopt});
        const auto reset = qScopeGuard([&] {
            for (const auto &[name, value] : saved)
                value ? qputenv(name, *value) : qunsetenv(name);
        });
        qputenv("PATH", root.path().toUtf8());
        qputenv("VISUAL", "");
        qputenv("EDITOR", "nvim");
        qputenv("TERMINAL", terminal.toUtf8());
        backend.openInEditor(folder);
        QFile output(terminal + ".out");
        QTRY_VERIFY(output.size() > 0);
        QVERIFY(output.open(QIODevice::ReadOnly));
        QCOMPARE(output.readAll(), "-e\nnvim\n" + folder.toUtf8() + "\n");
        QVERIFY(output.remove());
        const auto file = folder + "/a file & $name.txt";
        QVERIFY(write(file, "text\n"));
        backend.openInEditor(file);
        QTRY_VERIFY_WITH_TIMEOUT(output.size() > 0, 1500);
        QVERIFY(output.open(QIODevice::ReadOnly));
        QCOMPARE(output.readAll(), "-e\nnvim\n" + file.toUtf8() + "\n");
    }

    void undoKeepsTheIndexWorktreeAndMessage() {
        QTemporaryDir dir;
        const QString repo = makeRepository(dir.filePath("project"));
        const auto first = git(repo, {"rev-parse", "HEAD"});
        write(repo + "/readme.md", "committed\n");
        git(repo, {"commit", "-qam", "Improve the guide", "-m", "Add examples."});
        const QString sha = QString::fromUtf8(git(repo, {"rev-parse", "HEAD"}).trimmed());
        write(repo + "/later.txt", "staged\n");
        git(repo, {"add", "later.txt"});
        write(repo + "/later.txt", "unstaged\n");
        const auto index = git(repo, {"ls-files", "--stage"});
        const auto edits = git(repo, {"diff"});

        Backend backend({dir.path()}, dir.filePath("settings.json"));
        QTRY_COMPARE(backend.commitInfo().value("sha").toString(), sha);
        QCOMPARE(backend.undoableCommit(), sha);
        backend.undoCommit(sha);
        QTRY_COMPARE(backend.busy(), QString());
        QVERIFY2(backend.error().isEmpty(), qPrintable(backend.error()));
        QCOMPARE(git(repo, {"rev-parse", "HEAD"}), first);
        QCOMPARE(git(repo, {"ls-files", "--stage"}), index);
        QCOMPARE(git(repo, {"diff"}), edits);
        QCOMPARE(backend.draft().value("summary").toString(), "Improve the guide");
        QCOMPARE(backend.draft().value("description").toString(), "Add examples.");
        QTRY_COMPARE(backend.changes().size(), 2);
        QVERIFY(backend.undoableCommit().isEmpty());
    }

    void undoRechecksBranchAndFetchedRemotes() {
        QTemporaryDir dir;
        const QString repo = makeRepository(dir.filePath("project"));
        git(repo, {"commit", "--allow-empty", "-qm", "Second"});
        const auto sha = QString::fromLatin1(git(repo, {"rev-parse", "HEAD"}).trimmed());
        Backend backend({dir.path()}, dir.filePath("settings.json"));
        QTRY_COMPARE(backend.commitInfo().value("sha").toString(), sha);
        backend.updateDraft("In progress", "Keep this");

        // Another client switched branches without changing the tip.
        git(repo, {"switch", "-qc", "side"});
        backend.undoCommit(sha);
        QTRY_COMPARE(backend.busy(), QString());
        QCOMPARE(git(repo, {"rev-parse", "main"}).trimmed(), sha.toLatin1());
        QTRY_COMPARE(backend.branch(), "side");
        backend.clearError();

        // A fetch while the dialog is open reveals the tip on another remote.
        git(repo, {"update-ref", "refs/remotes/second/topic", sha});
        backend.undoCommit(sha);
        QTRY_COMPARE(backend.busy(), QString());
        QCOMPARE(git(repo, {"rev-parse", "HEAD"}).trimmed(), sha.toLatin1());
        QTRY_VERIFY(backend.undoableCommit().isEmpty());
        git(repo, {"update-ref", "-d", "refs/remotes/second/topic"});
        backend.switchBranch("main", false);
        QTRY_COMPARE(backend.branch(), "main");
        QTRY_COMPARE(backend.undoableCommit(), sha);
        backend.undoCommit(sha);
        QTRY_COMPARE(backend.busy(), QString());
        QTRY_COMPARE(backend.commits().size(), 1);
        QCOMPARE(backend.draft().value("summary").toString(), "In progress");
        QCOMPARE(backend.draft().value("description").toString(), "Keep this");
    }

    void commitsOnlyTheTickedFiles() {
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.currentPath(), repo);
        QTRY_COMPARE(backend.branch(), QString("main"));

        write(repo + "/readme.md", "hello\nworld\n");
        write(repo + "/notes.txt", "draft\n");
        backend.refresh();
        QTRY_COMPARE(backend.changes().size(), 2);
        QTRY_VERIFY(!backend.diff().isEmpty());

        const int notes = int(names(backend.changes(), "path").indexOf("notes.txt"));
        backend.setIncluded(notes, false);
        QCOMPARE(backend.includedCount(), 1);
        QSignalSpy committed(&backend, &Backend::committed);
        backend.commit("Say more", "The readme greets the world.");
        QTRY_COMPARE(committed.count(), 1);
        QTRY_COMPARE(backend.changes().size(), 1);
        QCOMPARE(backend.changes()[0].toMap().value("path").toString(), QString("notes.txt"));
        // An unticked file stays unticked once the list is read again.
        QVERIFY(!backend.changes()[0].toMap().value("included").toBool());
        QCOMPARE(git(repo, {"log", "-1", "--format=%B"}).trimmed(), QByteArray("Say more\n\nThe readme greets the world."));
        QCOMPARE(git(repo, {"show", "--format=", "--name-only", "HEAD"}).trimmed(), QByteArray("readme.md"));

        // The new commit is first in History, with its file and diff.
        QTRY_COMPARE(backend.commits().size(), 2);
        QCOMPARE(backend.commits()[0].toMap().value("summary").toString(), QString("Say more"));
        QTRY_COMPARE(backend.commitInfo().value("summary").toString(), QString("Say more"));
        QCOMPARE(names(backend.commitFiles(), "path"), QStringList{"readme.md"});
        QTRY_VERIFY(names(backend.commitDiff(), "t").contains("world"));
        backend.selectCommit(1);
        QTRY_COMPARE(backend.commitInfo().value("summary").toString(), QString("First"));
    }

    void discardingSendsFilesToTheTrash() {
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        write(repo + "/gone.txt", "tracked\n");
        git(repo, {"add", "gone.txt"});
        git(repo, {"commit", "-q", "-m", "Add gone"});
        Backend backend({root.path()}, root.filePath("settings.json"));
        QStringList trashed;
        const QString trash = root.filePath("trash");
        QDir().mkpath(trash);
        backend.setTrash([&](const QString &path) {
            trashed << QFileInfo(path).fileName();
            return QFile::rename(path, trash + "/" + QFileInfo(path).fileName());
        });
        QTRY_COMPARE(backend.branch(), QString("main"));

        write(repo + "/readme.md", "changed\n");
        write(repo + "/added.txt", "staged\n");
        git(repo, {"add", "added.txt"});
        write(repo + "/loose.txt", "untracked\n");
        QFile::remove(repo + "/gone.txt");
        backend.refresh();
        QTRY_COMPARE(backend.changes().size(), 4);

        // One file: its edit goes to the Trash, the committed text comes back.
        backend.discardChange(int(names(backend.changes(), "path").indexOf("readme.md")));
        QTRY_COMPARE(backend.changes().size(), 3);
        QCOMPARE(trashed, QStringList{"readme.md"});
        QCOMPARE(QFile(trash + "/readme.md").exists(), true);
        QFile readme(repo + "/readme.md");
        QVERIFY(readme.open(QIODevice::ReadOnly));
        QCOMPARE(readme.readAll(), git(repo, {"show", "HEAD:readme.md"}));

        // Everything else: a staged new file, an untracked one, a deletion.
        backend.discardAll();
        QTRY_VERIFY(backend.changes().isEmpty());
        QTRY_COMPARE(backend.busy(), QString());
        trashed.sort();
        QCOMPARE(trashed, (QStringList{"added.txt", "loose.txt", "readme.md"}));
        QVERIFY(QFileInfo::exists(repo + "/gone.txt"));
        QVERIFY(git(repo, {"status", "--porcelain"}).isEmpty());

        // A file the Trash refuses keeps its changes, and the window hears why.
        backend.setTrash([](const QString &) { return false; });
        write(repo + "/readme.md", "kept\n");
        backend.refresh();
        QTRY_COMPARE(backend.changes().size(), 1);
        backend.discardAll();
        QTRY_VERIFY(backend.error().contains("readme.md"));
        QCOMPARE(backend.changes().size(), 1);
    }

    void stashesAreMadeShownRestoredAndDeleted() {
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.branch(), QString("main"));

        write(repo + "/readme.md", "one change\n");
        write(repo + "/new.txt", "fresh\n");
        backend.refresh();
        QTRY_COMPARE(backend.changes().size(), 2);

        // One file at a time, untracked or not.
        backend.stashChange(int(names(backend.changes(), "path").indexOf("new.txt")));
        QTRY_COMPARE(backend.stashes().size(), 1);
        QTRY_COMPARE(names(backend.changes(), "path"), QStringList{"readme.md"});
        QVERIFY(!QFileInfo::exists(repo + "/new.txt"));
        QCOMPARE(backend.stashes()[0].toMap().value("branch").toString(), QString("main"));

        backend.stashAll();
        QTRY_COMPARE(backend.stashes().size(), 2);
        QTRY_VERIFY(backend.changes().isEmpty());

        // The older stash shows its untracked file and that file's diff.
        backend.selectStash(1);
        QCOMPARE(backend.selectedStash(), 1);
        QTRY_COMPARE(names(backend.stashFiles(), "path"), QStringList{"new.txt"});
        QTRY_VERIFY(names(backend.stashDiff(), "t").contains("fresh"));
        backend.selectStash(0);
        QTRY_COMPARE(names(backend.stashFiles(), "path"), QStringList{"readme.md"});
        QTRY_VERIFY(names(backend.stashDiff(), "t").contains("one change"));

        // Restoring brings it back and removes it; the selection goes too.
        backend.restoreStash(0);
        QTRY_COMPARE(backend.stashes().size(), 1);
        QTRY_COMPARE(names(backend.changes(), "path"), QStringList{"readme.md"});
        QCOMPARE(backend.selectedStash(), -1);
        // Picking a changed file leaves a stash on show.
        backend.selectStash(0);
        backend.selectChange(0);
        QCOMPARE(backend.selectedStash(), -1);

        // A stash made on another branch belongs to that branch.
        git(repo, {"switch", "-q", "-c", "elsewhere"});
        write(repo + "/elsewhere.txt", "other\n");
        git(repo, {"stash", "push", "-q", "--include-untracked", "--", "elsewhere.txt"});
        git(repo, {"switch", "-q", "main"});
        backend.refresh();
        QTRY_COMPARE(backend.branch(), QString("main"));
        QTest::qWait(200);
        QCOMPARE(backend.stashes().size(), 1);
        QCOMPARE(git(repo, {"stash", "list"}).count('\n'), 2);

        backend.dropStash(0);
        QTRY_VERIFY(backend.stashes().isEmpty());
        QCOMPARE(git(repo, {"stash", "list"}).count('\n'), 1);
        git(repo, {"stash", "drop", "-q"});
        QVERIFY(git(repo, {"stash", "list"}).isEmpty());
        QVERIFY(!QFileInfo::exists(repo + "/new.txt"));
    }

    void stashListIsParsed() {
        const QVariantList stashes = Backend::parseStashes(
            "stash@{0}\x1f" "aaa\x1f" "On feature/x: try: again\x1f" "100\n"
            "stash@{1}\x1f" "bbb\x1f" "WIP on main: 1234567 Subject line\x1f" "50\n");
        QCOMPARE(stashes.size(), 2);
        QCOMPARE(stashes[0].toMap().value("branch").toString(), QString("feature/x"));
        QCOMPARE(stashes[0].toMap().value("message").toString(), QString("try: again"));
        QCOMPARE(stashes[1].toMap().value("branch").toString(), QString("main"));
        QCOMPARE(stashes[1].toMap().value("message").toString(), QString());
        QCOMPARE(stashes[1].toMap().value("time").toLongLong(), 50);
    }

    void branchesAreCreatedAndSwitched() {
        QTemporaryDir root;
        const QString repo = makeRepository(root.filePath("project"));
        Backend backend({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.branch(), QString("main"));

        backend.createBranch("feature/login");
        QTRY_COMPARE(backend.branch(), QString("feature/login"));
        QTRY_COMPARE(names(backend.branches()), (QStringList{"feature/login", "main"}));
        backend.switchBranch("main", false);
        QTRY_COMPARE(backend.branch(), QString("main"));

        // A branch that can't be made says why, in git's words.
        backend.createBranch("main");
        QTRY_VERIFY(backend.error().contains("already exists"));
        backend.clearError();
        QVERIFY(backend.error().isEmpty());
    }

    void pushesPullsAndCountsAgainstTheRemote() {
        QTemporaryDir root;
        const QString origin = root.filePath("origin.git");
        git(root.path(), {"init", "-q", "--bare", "-b", "main", origin});
        const QString seed = makeRepository(root.filePath("seed"));
        git(seed, {"push", "-q", origin, "main"});
        git(root.path(), {"clone", "-q", origin, root.filePath("mine/project")});
        git(root.path(), {"clone", "-q", origin, root.filePath("theirs")});
        const QString mine = root.filePath("mine/project");

        Backend backend({root.filePath("mine")}, root.filePath("settings.json"));
        QTRY_COMPARE(backend.currentPath(), mine);
        QTRY_COMPARE(backend.upstream(), QString("origin/main"));
        QCOMPARE(backend.remote(), QString("origin"));

        write(mine + "/mine.txt", "mine\n");
        git(mine, {"add", "."});
        git(mine, {"commit", "-q", "-m", "Mine"});
        backend.refresh();
        QTRY_COMPARE(backend.ahead(), 1);
        QTRY_VERIFY(!backend.commits().isEmpty() && backend.commits()[0].toMap().value("unpushed").toBool());
        backend.push();
        QTRY_COMPARE(backend.busy(), QString());
        QTRY_COMPARE(backend.ahead(), 0);
        QVERIFY(backend.error().isEmpty());

        const QString theirs = root.filePath("theirs");
        git(theirs, {"pull", "-q"});
        write(theirs + "/theirs.txt", "theirs\n");
        git(theirs, {"add", "."});
        git(theirs, {"commit", "-q", "-m", "Theirs"});
        git(theirs, {"push", "-q"});

        backend.fetch();
        QTRY_COMPARE(backend.behind(), 1);
        QVERIFY(backend.lastFetched() > 0);
        backend.pull();
        QTRY_COMPARE(backend.behind(), 0);
        QVERIFY(QFileInfo::exists(mine + "/theirs.txt"));
    }

    void remembersTheLastRepository() {
        QTemporaryDir root;
        makeRepository(root.filePath("a"));
        const QString b = makeRepository(root.filePath("b"));
        {
            Backend backend({root.path()}, root.filePath("settings.json"));
            QTRY_VERIFY(!backend.scanning() && !backend.currentPath().isEmpty());
            backend.openRepository(b);
        }
        Backend again({root.path()}, root.filePath("settings.json"));
        QTRY_COMPARE(again.currentPath(), b);
        again.setShowAll(true);
        QTRY_COMPARE(again.repositories().size(), 2);
        QTRY_VERIFY(again.repositories()[1].toMap().value("known").toBool());
    }

    void foldersAreAddedRemovedAndRemembered() {
        QTemporaryDir root;
        const QString a = makeRepository(root.filePath("one/a"));
        const QString b = makeRepository(root.filePath("two/b"));
        {
            Backend backend({root.filePath("one")}, root.filePath("settings.json"));
            backend.setShowAll(true);
            QTRY_VERIFY(!backend.scanning());
            QCOMPARE(backend.repositories().size(), 1);

            QSignalSpy roots(&backend, &Backend::rootsChanged);
            QVERIFY(!backend.addRoot(root.filePath("missing")));
            QVERIFY(!backend.addRoot(root.filePath("one")));
            QVERIFY(backend.addRoot("file://" + root.filePath("two")));
            QCOMPARE(roots.count(), 1);
            QCOMPARE(backend.roots(), QStringList({root.filePath("one"), root.filePath("two")}));
            QTRY_VERIFY(!backend.scanning() && backend.repositories().size() == 2);

            backend.removeRoot(root.filePath("one"));
            QCOMPARE(backend.roots(), QStringList({root.filePath("two")}));
            QTRY_VERIFY(!backend.scanning() && backend.repositories().size() == 1);
            QCOMPARE(backend.repositories()[0].toMap().value("path").toString(), b);
        }
        // Without folders passed in, the saved ones are searched.
        Backend again({}, root.filePath("settings.json"));
        QCOMPARE(again.roots(), QStringList({root.filePath("two")}));
        Q_UNUSED(a);

        // Browse asks the desktop's chooser, and says why a pick isn't added.
        {
            Backend backend({root.filePath("two")}, root.filePath("browse.json"));
            auto *picker = new FakePicker;
            backend.setFilePicker(picker);
            QSignalSpy failed(&backend, &Backend::folderPickFailed);
            picker->answer = root.filePath("one");
            backend.browseFolder();
            QCOMPARE(backend.roots(), QStringList({root.filePath("two"), root.filePath("one")}));
            backend.browseFolder();
            QCOMPARE(failed.count(), 1);
            QCOMPARE(failed.last().first().toString(), QString("That folder is already in the list"));
            picker->failure = "no portal";
            backend.browseFolder();
            QCOMPARE(failed.last().first().toString(), QString("no portal"));
            QCOMPARE(picker->asked, 3);
            QTRY_VERIFY(!backend.scanning());
        }

        // On a first run there are none, rather than a guess.
        Backend first({}, root.filePath("fresh.json"));
        QVERIFY(first.roots().isEmpty());
        QTRY_VERIFY(!first.scanning());
        QVERIFY(first.repositories().isEmpty());
    }

    void repositoryNamesComeFromTheUrl() {
        QCOMPARE(Backend::repositoryName("git@github.com:acme/project.git"), QString("project"));
        QCOMPARE(Backend::repositoryName("https://github.com/acme/project"), QString("project"));
        QCOMPARE(Backend::repositoryName("https://github.com/acme/project.git/"), QString("project"));
        QCOMPARE(Backend::repositoryName("ssh://git@host:22/srv/repos/tool/.git"), QString("tool"));
        QCOMPARE(Backend::repositoryName("host:project"), QString("project"));
        QCOMPARE(Backend::repositoryName(""), QString());
    }

    void clonesIntoANewOrSearchedFolder() {
        QTemporaryDir root;
        const QString source = makeRepository(root.filePath("source/tool"));
        const QString url = QUrl::fromLocalFile(source).toString();
        QDir().mkpath(root.filePath("code"));
        Backend backend({root.filePath("code")}, root.filePath("settings.json"));
        QTRY_VERIFY(!backend.scanning());
        QCOMPARE(backend.defaultCloneLocation(), root.filePath("code"));

        // The plan says what's missing before anything runs.
        auto problem = [&](const QString &u, const QString &location, const QString &name) {
            return backend.clonePlan(u, location, name).value("problem").toString();
        };
        QVERIFY(!problem("", root.filePath("code"), "tool").isEmpty());
        QVERIFY(!problem("not a url", root.filePath("code"), "tool").isEmpty());
        QVERIFY(!problem(url, "", "tool").isEmpty());
        QVERIFY(!problem(url, root.filePath("code"), "").isEmpty());
        QVERIFY(!problem(url, root.filePath("code"), "a/b").isEmpty());
        QVERIFY(problem("git@github.com:acme/tool.git", root.filePath("code"), "tool").isEmpty());
        // ssh reads a host or user starting with "-" as an option.
        for (const char *option : {"ssh://-oProxyCommand=x/r", "ssh://me@-oProxyCommand=x/r", "-oProxyCommand=x@host:r",
                                   "me@-oProxyCommand=x:r"})
            QVERIFY2(!problem(option, root.filePath("code"), "tool").isEmpty(), option);
        QVERIFY(problem(url, root.filePath("code"), "tool").isEmpty());

        // Into a folder already searched: no new folder, and it opens.
        QVariantMap plan = backend.clonePlan(url, root.filePath("code"), "tool");
        QCOMPARE(plan.value("target").toString(), root.filePath("code/tool"));
        QVERIFY(!plan.value("addsFolder").toBool());
        QSignalSpy cloned(&backend, &Backend::cloned);
        QSignalSpy failed(&backend, &Backend::cloneFailed);
        backend.cloneRepository(url, root.filePath("code"), "tool");
        QVERIFY(backend.cloning());
        QTRY_COMPARE(cloned.count(), 1);
        QVERIFY(!backend.cloning());
        QCOMPARE(cloned.last().first().toString(), root.filePath("code/tool"));
        QVERIFY(QFileInfo(root.filePath("code/tool/readme.md")).isFile());
        QCOMPARE(backend.currentPath(), root.filePath("code/tool"));
        QCOMPARE(backend.roots(), QStringList({root.filePath("code")}));
        // It isn't on GitHub, so it is kept in the list.
        QTRY_VERIFY(!backend.scanning());
        QCOMPARE(names(backend.repositories()), QStringList({"tool"}));

        // The same place again is refused: the folder is there now.
        QVERIFY(!problem(url, root.filePath("code"), "tool").isEmpty());
        backend.cloneRepository(url, root.filePath("code"), "tool");
        QCOMPARE(failed.count(), 1);

        // Into a new folder, made on the way, which is searched from then on.
        const QString fresh = root.filePath("elsewhere/deeper");
        plan = backend.clonePlan(url, fresh, "copy");
        QVERIFY(plan.value("addsFolder").toBool());
        backend.cloneRepository(url, fresh, "copy");
        QTRY_COMPARE(cloned.count(), 2);
        QCOMPARE(backend.roots(), QStringList({root.filePath("code"), fresh}));
        QCOMPARE(backend.currentPath(), fresh + "/copy");
        QTRY_VERIFY(!backend.scanning());
        QCOMPARE(names(backend.repositories()), QStringList({"copy", "tool"}));
        // A folder inside one searched isn't added again.
        QVERIFY(!backend.clonePlan(url, fresh + "/inner", "x").value("addsFolder").toBool());

        // A clone git can't make says why in git's words, and leaves nothing.
        backend.cloneRepository(QUrl::fromLocalFile(root.filePath("missing")).toString(), fresh, "gone");
        QTRY_COMPARE(failed.count(), 2);
        QVERIFY(!failed.last().first().toString().isEmpty());
        QVERIFY(!QFileInfo::exists(fresh + "/gone"));

        // Saved with the folders, so the next start searches them too.
        Backend again({}, root.filePath("settings.json"));
        QCOMPARE(again.roots(), QStringList({root.filePath("code"), fresh}));
        QTRY_VERIFY(!again.scanning());

        // Browse for the location answers the clone, not the folder list.
        auto *picker = new FakePicker;
        backend.setFilePicker(picker);
        QSignalSpy picked(&backend, &Backend::cloneLocationPicked);
        picker->answer = root.filePath("source");
        backend.browseCloneLocation();
        QCOMPARE(picked.count(), 1);
        QCOMPARE(picked.last().first().toString(), root.filePath("source"));
        QCOMPARE(backend.roots().size(), 2);
    }

    void themeModeOverridesOnlyWhenItDiffers() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "accent = \"#112233\"\nbackground = \"#101010\"\n"));
        Theme theme(dir.path());
        QCOMPARE(theme.mode(), QString("system"));
        QVERIFY(!theme.light());

        QSignalSpy changed(&theme, &Theme::changed);
        theme.setMode("dark");
        QCOMPARE(theme.accent(), QColor("#112233"));
        theme.setMode("light");
        QVERIFY(theme.light());
        QCOMPARE(theme.background(), QColor("#ffffff"));
        theme.setMode("bogus");
        QCOMPARE(theme.mode(), QString("system"));
        QCOMPARE(theme.background(), QColor("#101010"));
        QCOMPARE(changed.count(), 3);
    }

    void themeFallsBack() {
        // Without Omarchy, Cleartree's own palettes, in the mode asked for;
        // the offscreen desktop has no preference, so "system" is dark.
        QTemporaryDir dir;
        Theme theme(dir.path());
        QVERIFY(!theme.omarchy());
        QCOMPARE(theme.accent(), QColor("#4493f8"));
        QCOMPARE(theme.accentForeground(), QColor("black"));
        QVERIFY(!theme.light());
        QCOMPARE(theme.radius(), 0);
        theme.setMode("light");
        QVERIFY(theme.light());
        QCOMPARE(theme.background(), QColor("#ffffff"));
        theme.setMode("dark");
        QCOMPARE(theme.background(), QColor("#0d1117"));

        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "accent = \"#112233\"\n"));
        Theme omarchy(dir.path());
        QVERIFY(omarchy.omarchy());
    }

    void themeKnowsTheDesktopsOwnPalette() {
        // What the desktop shows, like the app's icon, follows the desktop
        // whatever the window's mode: without Omarchy, Cleartree's own palette
        // in the desktop's brightness (dark offscreen, which has none)...
        QTemporaryDir dir;
        Theme theme(dir.path());
        theme.setMode("light");
        QCOMPARE(theme.background(), QColor("#ffffff"));
        QVERIFY(!theme.desktopLight());
        QCOMPARE(theme.desktopColors().value("background"), QColor("#0d1117"));

        // ...and with Omarchy, its theme's, even while the window is forced
        // into the other brightness.
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml",
                      "background = \"#fafafa\"\nforeground = \"#111111\"\naccent = \"#112233\"\n"));
        Theme omarchy(dir.path());
        omarchy.setMode("dark");
        QCOMPARE(omarchy.background(), QColor("#0d1117"));
        QVERIFY(omarchy.desktopLight());
        QCOMPARE(omarchy.desktopColors().value("background"), QColor("#fafafa"));
    }

    void appIconTakesThePalettesColors() {
        QFile bundled(":/cleartree.svg");
        QVERIFY(bundled.open(QIODevice::ReadOnly));
        const QByteArray original = bundled.readAll();
        QCOMPARE(appIconSvg({}), original);

        const QByteArray svg = appIconSvg({{"background", QColor("#000000")}, {"foreground", QColor("#ffffff")},
                                           {"accent", QColor("#123456")}, {"green", QColor("#00ff00")},
                                           {"red", QColor("#ff0000")}});
        for (const char *color : {"#000000", "#ffffff", "#123456", "#00ff00", "#ff0000"})
            QVERIFY2(svg.contains(color), color);
        // The unchanged line, between the background and foreground.
        QVERIFY(svg.contains(QColor::fromRgbF(0.35, 0.35, 0.35).name().toUtf8()));
        for (const char *color : {"#1a1b26", "#c0caf5", "#FFD60A", "#9ece6a", "#565f89", "#f7768e"})
            QVERIFY2(!svg.contains(color), color);

        // Cleartree knows its own icon in any colors, and only its own.
        QVERIFY(isAppIconSvg(original));
        QVERIFY(isAppIconSvg(svg));
        QVERIFY(!isAppIconSvg("<svg xmlns=\"http://www.w3.org/2000/svg\"/>"));
        QVERIFY(!isAppIconSvg({}));
    }

    void omarchyDrawingIsAnIconTemplate() {
        // Omarchy fills in {{ key }}, {{ mix a b n% }} and the like from each
        // theme; with those filled in, it is an SVG, using only keys every
        // theme resolves.
        QFile file(":/omarchy/cleartree.svg.tpl");
        QVERIFY(file.open(QIODevice::ReadOnly));
        const QString drawing = QString::fromUtf8(file.readAll());
        static const QRegularExpression token(R"(\{\{\s*([^}]*?)\s*\}\})");
        static const QRegularExpression known(R"(^(?:icon_[a-z_]+|green|foreground|mix icon_[a-z_]+ (?:icon_[a-z_]+|foreground) \d+%)$)");
        for (auto it = token.globalMatch(drawing); it.hasNext();) {
            const QString key = it.next().captured(1);
            QVERIFY2(known.match(key).hasMatch(), qPrintable(key));
        }
        QXmlStreamReader xml(QString(drawing).replace(token, "#808080"));
        while (!xml.atEnd())
            xml.readNext();
        QVERIFY2(!xml.hasError(), qPrintable(xml.errorString()));
    }

    void themeReadsThePalette() {
        QTemporaryDir dir;
        QVERIFY(QDir(dir.path()).mkpath("theme"));
        QVERIFY(write(dir.path() + "/theme/colors.toml", "mode = \"light\"\n"
                                                         "theme_type = \"dark\"\n"
                                                         "accent = \"#112233\"\n"
                                                         "bg = #fafafa # paper\n"
                                                         "foreground = '#202020'\n"
                                                         "color1 = \"#aa0000\"\n"));

        Theme theme(dir.path());
        QCOMPARE(theme.accent(), QColor("#112233"));
        QCOMPARE(theme.accentForeground(), QColor("white"));
        QCOMPARE(theme.background(), QColor("#fafafa"));
        QCOMPARE(theme.foreground(), QColor("#202020"));
        QCOMPARE(theme.colors().value("red").value<QColor>(), QColor("#aa0000"));
        QVERIFY(theme.light());
    }

    void themeAsksHyprlandAgainOnlyWhenItReloads() {
        // The fake Hyprland lives outside the theme directory, whose changes
        // the Theme also follows.
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));

        // Once on start, and once more when the event socket connects.
        Theme theme(dir.path(), nullptr, command, events.fullServerName());
        QTRY_VERIFY(events.hasPendingConnections());
        QLocalSocket *hyprland = events.nextPendingConnection();
        QTRY_COMPARE(lines(hypr.filePath("calls")), 2);
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":10}"));
        QTest::qWait(300);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        // Events arrive in pieces; only a whole configreloaded line counts.
        hyprland->write("activewindow>>kitty,~\nconfigrel");
        hyprland->flush();
        QTest::qWait(100);
        QCOMPARE(lines(hypr.filePath("calls")), 2);
        hyprland->write("oaded>>\n");
        QTRY_COMPARE(theme.radius(), 10);
        QCOMPARE(lines(hypr.filePath("calls")), 3);
    }

    void themeReachesHyprlandOnceItListens() {
        QTemporaryDir dir, hypr;
        const QString command = fakeHyprctl(hypr.path());
        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":4}"));
        Theme theme(dir.path(), nullptr, command, hypr.filePath("events.sock"));
        QTRY_COMPARE(theme.radius(), 4);

        QVERIFY(write(hypr.filePath("response.json"), "{\"int\":8}"));
        QLocalServer events;
        QVERIFY(events.listen(hypr.filePath("events.sock")));
        QTRY_VERIFY_WITH_TIMEOUT(events.hasPendingConnections(), 5000);
        QTRY_COMPARE(theme.radius(), 8);
    }

    void translatorFallsBackToEnglish() {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("en"));
        QVERIFY(translator.translate("Main", "Save").isNull());
    }

    void translatorFollowsTheLanguageFile() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "pt-BR\n"));
        QVERIFY(write(dir.path() + "/pt.json", R"({"Save": "Guardar", "Open": "Abrir"})"));
        QVERIFY(write(dir.path() + "/pt-BR.json", R"({"Save": "Salvar"})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QString("pt-BR"));
        QCOMPARE(translator.translate("Main", "Save"), QString("Salvar"));
        QCOMPARE(translator.translate("Main", "Open"), QString("Abrir"));
        QVERIFY(translator.translate("Main", "Quit").isNull());
    }

    void translatorSeesAFirstPick() {
        // Before the first pick there is no ~/.config/omarchy to watch.
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/da.json", R"({"Save": "Gem"})"));
        Translator translator(dir.path() + "/omarchy/language", dir.path());
        QVERIFY(QDir(dir.path()).mkpath("omarchy"));
        QVERIFY(write(dir.path() + "/omarchy/language", "da\n"));
        QTRY_COMPARE(translator.translate("Main", "Save"), QString("Gem"));
    }

    void translatorPicksPluralForms() {
        QTemporaryDir dir;
        QVERIFY(write(dir.path() + "/language", "ru\n"));
        QVERIFY(write(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"},
                                                   "%n files": {"one": "%n file", "other": "%n files"}})"));
        QVERIFY(write(dir.path() + "/ru.json", R"({"%n clips": {"one": "%n клип", "few": "%n клипа", "many": "%n клипов", "other": "%n клипа"}})"));

        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 21), QString("%n клип"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 22), QString("%n клипа"));
        QCOMPARE(translator.translate("Main", "%n clips", nullptr, 25), QString("%n клипов"));
        // An untranslated counted string falls back to English, with English rules.
        QCOMPARE(translator.translate("Main", "%n files", nullptr, 21), QString("%n files"));
    }

    void englishCatalogListsEveryString() {
        // en.json is what translators work from: every text the sources
        // translate is in it, as itself or, when counted, as its English
        // plural forms, and nothing else is.
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        QStringList problems;
        const QMap<QString, bool> used = translatables(sources, &problems);
        const QJsonObject english = readCatalog(sources + "/i18n/en.json");
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonValue value = english.value(it.key());
            if (value.isUndefined())
                problems << "missing from en.json: " + it.key();
            else if (it.value() && (value.toObject().keys() != QStringList{"one", "other"}
                                    || value.toObject().value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms: " + it.key();
            else if (!it.value() && value.toString() != it.key())
                problems << "should be itself: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.contains(key))
                problems << "in en.json but no source translates it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void catalogsMatchTheEnglishOne() {
        // A catalog may lack a string (it shows in English meanwhile), but what
        // it has translates something in en.json, with the same placeholders,
        // and a counted string has every form its language uses.
        const QString folder = QFileInfo(QFINDTESTDATA("../src/i18n/en.json")).absolutePath();
        const QJsonObject english = readCatalog(folder + "/en.json");
        QStringList problems;
        for (const QFileInfo &file : QDir(folder).entryInfoList({"*.json"}, QDir::Files)) {
            const QString code = file.completeBaseName();
            const QJsonObject catalog = readCatalog(file.filePath());
            if (catalog.isEmpty())
                problems << code + ": not a JSON object, or empty";
            // Some languages reach a form only at a million ("many" in French).
            QSet<QString> categories{"other", Translator::pluralCategory(code, 1000000)};
            for (long long n = 0; n <= 1000; ++n)
                categories << Translator::pluralCategory(code, n);
            for (auto it = catalog.begin(); it != catalog.end(); ++it) {
                const QString where = code + ": " + it.key() + ": ";
                const QJsonValue source = english.value(it.key());
                if (source.isUndefined()) {
                    problems << where + "not in en.json";
                } else if (source.isString()) {
                    if (!it.value().isString() || it.value().toString().isEmpty())
                        problems << where + "needs a translation";
                    else if (placeholders(it.value().toString()) != placeholders(it.key()))
                        problems << where + "has other placeholders than the English";
                } else {
                    const QJsonObject forms = it.value().toObject();
                    const QStringList wanted = placeholders(source.toObject().value("other").toString());
                    for (const QString &category : categories)
                        if (forms.value(category).toString().isEmpty())
                            problems << where + "needs its " + category + " form";
                    // A form other than "other" may say its number in words.
                    for (auto form = forms.begin(); form != forms.end(); ++form) {
                        const QStringList has = placeholders(form.value().toString());
                        QStringList needed = wanted;
                        if (form.key() != "other")
                            needed.removeIf([&](const QString &p) { return p.endsWith('n') && !has.contains(p); });
                        if (has != needed)
                            problems << where + form.key() + " has other placeholders than the English";
                    }
                }
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void confirmsPublishAndPush() {
        QTemporaryDir dir;
        const QString repo = makeRepository(dir.filePath("repos/project"));
        const QString remote = dir.filePath("origin.git");
        git(dir.path(), {"init", "-q", "--bare", "-b", "main", remote});
        git(repo, {"remote", "add", "origin", remote});
        Translator translator(dir.filePath("language"));
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend({dir.filePath("repos")}, dir.filePath("settings.json"));
        QQmlApplicationEngine engine;
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window && QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));
        QTRY_COMPARE(backend.remote(), QString("origin"));
        auto *dialog = window->findChild<QObject *>("confirm");
        QVERIFY(dialog);
        auto *footer = dialog->property("footer").value<QQuickItem *>();
        auto click = [&](QQuickItem *button) {
            QVERIFY(button && button->isVisible());
            QVERIFY(QQuickTest::qWaitForPolish(window));
            QTest::mouseClick(window, Qt::LeftButton, {},
                button->mapToScene(QPointF(button->width() / 2, button->height() / 2)).toPoint());
        };
        auto *toolbar = item(window->contentItem(), "remoteButton");
        auto *suggestion = item(window->contentItem(), "suggestion");
        auto *cancel = item(footer, "confirmCancel");
        auto *accept = item(footer, "confirmAccept");
        QVERIFY(toolbar && suggestion && cancel && accept);
        const auto remoteHead = [&] { return git(remote, {"for-each-ref", "--format=%(objectname)", "refs/heads/main"}); };
        QSignalSpy actions(&backend, &Backend::busyChanged);

        click(toolbar);
        QTRY_VERIFY(dialog->property("opened").toBool());
        QCOMPARE(dialog->property("title").toString(), QString("Publish branch?"));
        QVERIFY(dialog->property("message").toString().contains("main"));
        QVERIFY(dialog->property("message").toString().contains("origin"));
        QVERIFY(cancel->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QVERIFY(actions.isEmpty());
        QVERIFY(remoteHead().isEmpty());

        // Publishing with unresolved files leads to the conflict, never a push.
        git(repo, {"switch", "-qc", "other"});
        write(repo + "/readme.md", "other\n");
        git(repo, {"commit", "-qam", "Other"});
        git(repo, {"switch", "-q", "main"});
        write(repo + "/readme.md", "mine\n");
        git(repo, {"commit", "-qam", "Mine"});
        QCOMPARE(QProcess::execute("git", {"-C", repo, "merge", "--no-commit", "other"}), 1);
        backend.refresh();
        QTRY_COMPARE(names(backend.changes(), "status"), QStringList{"U"});
        click(toolbar);
        QTRY_VERIFY(dialog->property("opened").toBool());
        QCOMPARE(accept->property("text").toString(), "Review conflicts");
        click(accept);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QCOMPARE(window->property("tab").toInt(), 0);
        QCOMPARE(backend.selectedChange(), 0);
        QVERIFY(actions.isEmpty());
        QVERIFY(remoteHead().isEmpty());
        auto *resolve = item(window->contentItem(), "markResolved");
        QVERIFY(resolve && resolve->isVisible());
        click(resolve);
        QTRY_VERIFY(dialog->property("opened").toBool());
        click(accept);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QTRY_VERIFY(!backend.error().isEmpty());
        QVERIFY(!git(repo, {"ls-files", "-u"}).isEmpty());
        backend.clearError();
        // A whitespace rule from .gitattributes doesn't stand in the way.
        write(repo + "/.gitattributes", "readme.md whitespace=trailing-space\n");
        write(repo + "/readme.md", "resolved \n");
        write(repo + "/untouched.md", "not staged\n");
        click(resolve);
        QTRY_VERIFY(dialog->property("opened").toBool());
        click(accept);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QTRY_VERIFY(backend.conflicts().isEmpty());
        QCOMPARE(git(repo, {"diff", "--cached", "--name-only"}), "readme.md\n");
        QCOMPARE(git(repo, {"show", ":readme.md"}), "resolved \n");
        QTest::keyClick(window, Qt::Key_P, Qt::ControlModifier);
        QTRY_VERIFY(dialog->property("opened").toBool());
        QCOMPARE(dialog->property("title").toString(), "Finish the Git operation first");
        click(cancel);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QVERIFY(remoteHead().isEmpty());
        QVERIFY(QFile::remove(repo + "/untouched.md"));
        QVERIFY(QFile::remove(repo + "/.gitattributes"));
        git(repo, {"merge", "--abort"});
        backend.refresh();
        QTRY_VERIFY(backend.changes().isEmpty());

        // A fast rejection can arrive while the confirmation is still closing.
        auto *failure = window->findChild<QObject *>("pushError");
        QVERIFY(failure);
        const QString hook = remote + "/hooks/pre-receive";
        QVERIFY(QDir().mkpath(remote + "/hooks"));
        git(remote, {"config", "core.hooksPath", remote + "/hooks"});
        const auto rejectPush = [&](const QString &title) {
            QVERIFY(write(hook, "#!/bin/sh\necho 'Branch policy rejected https://test:secret@example.org/repo' >&2\nexit 1\n"));
            QVERIFY(QFile::setPermissions(hook, QFile::ReadOwner | QFile::ExeOwner));
            click(toolbar);
            QTRY_VERIFY(dialog->property("opened").toBool());
            click(accept);
            QTRY_VERIFY(failure->property("opened").toBool());
            QTRY_VERIFY(!dialog->property("visible").toBool());
            QCOMPARE(failure->property("title").toString(), title);
            const QString details = failure->property("details").toString();
            QVERIFY(details.contains("Branch policy rejected https://example.org/repo"));
            QVERIFY(!details.contains("secret"));
            QVERIFY(!item(window->contentItem(), "errorBar")->isVisible());
            QVERIFY(backend.error().isEmpty());
            QTest::keyClick(window, Qt::Key_Escape);
            QTRY_VERIFY(!failure->property("visible").toBool());
            QVERIFY(QFile::remove(hook));
        };
        rejectPush("Publish failed");
        QVERIFY(remoteHead().isEmpty());
        QVERIFY(backend.upstream().isEmpty());
        actions.clear();
        QTest::keyClick(window, Qt::Key_P, Qt::ControlModifier);
        QTRY_VERIFY(dialog->property("opened").toBool());
        QVERIFY(actions.isEmpty());
        click(accept);
        QTRY_COMPARE(backend.upstream(), QString("origin/main"));
        QTRY_VERIFY(!dialog->property("visible").toBool());
        const QByteArray first = git(repo, {"rev-parse", "HEAD"});
        QCOMPARE(remoteHead(), first);

        git(repo, {"commit", "--allow-empty", "-qm", "Second"});
        backend.refresh();
        QTRY_COMPARE(backend.ahead(), 1);
        // The preview leads to the exact local commit, where Undo asks first.
        click(toolbar);
        QTRY_VERIFY(dialog->property("opened").toBool());
        auto *preview = item(dialog->property("contentItem").value<QQuickItem *>(), "reviewCommit");
        QVERIFY(preview && preview->isVisible());
        click(preview);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QTRY_COMPARE(window->property("tab").toInt(), 1);
        auto *undo = item(window->contentItem(), "undoCommit");
        QVERIFY(undo && undo->isVisible());
        click(undo);
        QTRY_VERIFY(dialog->property("opened").toBool());
        QCOMPARE(dialog->property("title").toString(), "Undo local commit?");
        QVERIFY(cancel->hasActiveFocus());
        click(cancel);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QCOMPARE(backend.ahead(), 1);
        click(undo);
        QTRY_VERIFY(dialog->property("opened").toBool());
        click(accept);
        QTRY_COMPARE(backend.ahead(), 0);
        QTRY_COMPARE(window->property("tab").toInt(), 0);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QCOMPARE(git(repo, {"rev-parse", "HEAD"}), first);
        QCOMPARE(backend.draft().value("summary").toString(), "Second");
        git(repo, {"commit", "--allow-empty", "-qm", "Second"});
        backend.refresh();
        QTRY_COMPARE(backend.ahead(), 1);
        rejectPush("Push failed");
        QCOMPARE(remoteHead(), first);
        actions.clear();
        click(suggestion);
        QTRY_VERIFY(dialog->property("opened").toBool());
        QCOMPARE(dialog->property("title").toString(), QString("Push commits?"));
        QVERIFY(dialog->property("message").toString().contains("1 commit ahead"));
        QVERIFY(dialog->property("message").toString().contains("origin/main"));
        click(cancel);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QVERIFY(actions.isEmpty());
        QCOMPARE(remoteHead(), first);

        // A confirmation for an older branch state must not authorize new commits.
        click(toolbar);
        QTRY_VERIFY(dialog->property("opened").toBool());
        git(repo, {"commit", "--allow-empty", "-qm", "Third"});
        backend.refresh();
        QTRY_COMPARE(backend.ahead(), 2);
        QTRY_VERIFY(!dialog->property("visible").toBool());
        QTest::keyClick(window, Qt::Key_P, Qt::ControlModifier);
        QTRY_VERIFY(dialog->property("opened").toBool());
        QVERIFY(dialog->property("message").toString().contains("2 commits ahead"));
        QVERIFY(actions.isEmpty());
        QCOMPARE(remoteHead(), first);
        click(accept);
        QTRY_COMPARE(backend.ahead(), 0);
        QCOMPARE(remoteHead(), git(repo, {"rev-parse", "HEAD"}));
        QVERIFY(backend.error().isEmpty());

        QTRY_VERIFY(!dialog->property("visible").toBool());
        // A remote commit arriving after the last fetch is a rejected push,
        // not a local file conflict. Fetch brings the warning into the preview.
        const QString other = dir.filePath("other");
        git(dir.path(), {"clone", "-q", remote, other});
        git(other, {"commit", "--allow-empty", "-qm", "Remote only"});
        git(other, {"push", "-q"});
        const auto remoteTip = remoteHead();
        git(repo, {"commit", "--allow-empty", "-qm", "Local only"});
        backend.refresh();
        QTRY_COMPARE(backend.ahead(), 1);
        click(toolbar);
        QTRY_VERIFY(dialog->property("opened").toBool());
        click(accept);
        QTRY_VERIFY(failure->property("opened").toBool());
        auto *fetch = item(failure->property("footer").value<QQuickItem *>(), "fetchAfterRejection");
        QVERIFY(fetch && fetch->isVisible());
        // A remote's name, like a branch's, is shown as written, never as HTML.
        QCOMPARE(fetch->property("contentItem").value<QQuickItem *>()->property("textFormat").toInt(), int(Qt::PlainText));
        QQmlExpression tip(qmlContext(window), window->contentItem(), "ToolTip.toolTip.contentItem.textFormat");
        QCOMPARE(tip.evaluate().toInt(), int(Qt::PlainText));
        click(fetch);
        QTRY_COMPARE(backend.behind(), 1);
        QTRY_VERIFY(!failure->property("visible").toBool());
        QTest::keyClick(window, Qt::Key_P, Qt::ControlModifier);
        QTRY_VERIFY(dialog->property("opened").toBool());
        QCOMPARE(dialog->property("title").toString(), "Branches have diverged");
        QCOMPARE(accept->property("text").toString(), "Open in terminal");
        click(cancel);
        QCOMPARE(remoteHead(), remoteTip);
        // With nothing to commit, the window offers the same review, and its
        // key hint names the key that opens it rather than a plain pull.
        auto *noChanges = item(window->contentItem(), "noChanges");
        QTRY_VERIFY(noChanges && noChanges->isVisible());
        QCOMPARE(suggestion->property("text").toString(), "Review");
        QCOMPARE(noChanges->property("shortcut").toString(), "Ctrl+P");
    }

    void windowLoadsAndAnswersTheKeyboard() {
        // A temp language, theme and repository, so the test never depends
        // on the desktop's or the user's.
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        const QString repo = makeRepository(dir.filePath("repos/project"));
        git(repo, {"remote", "add", "origin", "git@github.com:acme/project.git"});
        git(repo, {"worktree", "add", "-q", "-b", "side", dir.filePath("repos/project-side")});
        write(repo + "/readme.md", "hello\nagain\n");
        Backend backend({dir.filePath("repos")}, dir.filePath("settings.json"));
        // Never the user's Trash.
        QDir().mkpath(dir.filePath("trash"));
        backend.setTrash([&](const QString &path) {
            return QFile::rename(path, dir.filePath("trash/") + QFileInfo(path).fileName());
        });

        QQmlApplicationEngine engine;
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        QTRY_COMPARE(backend.changes().size(), 1);
        auto *changes = item(window->contentItem(), "changesList");
        QVERIFY(changes);
        QTRY_COMPARE(changes->property("count").toInt(), 1);
        QTRY_VERIFY(item(window->contentItem(), "diffLines")->property("count").toInt() > 0);

        // A double-click opens the actual working file, without toggling inclusion.
        {
            const auto previous = qgetenv("PATH");
            const auto reset = qScopeGuard([&] { qputenv("PATH", previous); });
            const QString editor = dir.filePath("omarchy-launch-editor");
            QVERIFY(write(editor, "#!/bin/sh\nprintf '%s\\n' \"$#\" \"$1\" > \"$0.out\"\n"));
            QVERIFY(QFile::setPermissions(editor, QFile::ReadOwner | QFile::ExeOwner));
            qputenv("PATH", dir.path().toUtf8() + ":" + previous);
            QVERIFY(QQuickTest::qWaitForPolish(window));
            QTest::mouseDClick(window, Qt::LeftButton, {}, changes->mapToScene(QPointF(100, 20)).toPoint());
            QFile output(editor + ".out");
            QTRY_VERIFY_WITH_TIMEOUT(output.size() > 0, 1500);
            QVERIFY(output.open(QIODevice::ReadOnly));
            QCOMPARE(output.readAll(), "1\n" + repo.toUtf8() + "/readme.md\n");
            QCOMPARE(backend.includedCount(), 1);
            output.close();

            // A deleted file has nothing to open, and says nothing about it.
            QVERIFY(output.remove());
            QVERIFY(QFile::remove(repo + "/readme.md"));
            backend.refresh();
            QTRY_COMPARE(names(backend.changes(), "status"), QStringList{"D"});
            QVERIFY(QQuickTest::qWaitForPolish(window));
            QTest::mouseDClick(window, Qt::LeftButton, {}, changes->mapToScene(QPointF(100, 20)).toPoint());
            QTest::qWait(300);
            QVERIFY(!output.exists());
            QVERIFY(backend.error().isEmpty());
            QVERIFY(write(repo + "/readme.md", "hello\nagain\n"));
            backend.refresh();
            QTRY_COMPARE(names(backend.changes(), "status"), QStringList{"M"});
        }

        // Split mode follows the pane width without losing the user's choice.
        auto *changesDiff = item(window->contentItem(), "changesDiff");
        QVERIFY(changesDiff);
        auto *splitMode = item(changesDiff, "splitMode");
        QVERIFY(splitMode && splitMode->isVisible());
        const QSize originalSize = window->size();
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTest::mouseClick(window, Qt::LeftButton, {},
                          splitMode->mapToScene(QPointF(splitMode->width() / 2, splitMode->height() / 2)).toPoint());
        QTRY_VERIFY(changesDiff->property("split").toBool());
        window->resize(720, 520);
        QTRY_VERIFY(!changesDiff->property("split").toBool());
        QVERIFY(!splitMode->isVisible());
        window->resize(originalSize);
        QTRY_VERIFY(changesDiff->property("split").toBool());
        QTest::keyClick(window, Qt::Key_D, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(!changesDiff->property("split").toBool());

        // The button names the target branch directly.
        auto *button = item(window->contentItem(), "commitButton");
        QVERIFY(button);
        QTRY_COMPARE(button->property("text").toString(), QString("Commit to %1").arg(backend.branch()));
        auto *message = item(window->contentItem(), "commitMessage");
        QVERIFY(message);
        const auto checkButtonInsets = [&] {
            QVERIFY(QQuickTest::qWaitForPolish(window));
            QCOMPARE(button->mapToItem(message, QPointF()).x(), 10.0);
            QCOMPARE(message->width() - button->mapToItem(message, QPointF(button->width(), 0)).x(), 10.0);
        };
        checkButtonInsets();

        // Space unticks the file, and the commit button waits for a summary.
        QVERIFY(!button->property("enabled").toBool());
        QTest::keyClick(window, Qt::Key_Space);
        QCOMPARE(backend.includedCount(), 0);
        QTest::keyClick(window, Qt::Key_Space);
        QCOMPARE(backend.includedCount(), 1);

        // Type a summary and commit from the keyboard.
        auto *summary = item(window->contentItem(), "summary");
        summary->forceActiveFocus();
        for (const char c : QByteArray("Greet again"))
            QTest::keyClick(window, c);
        QTRY_VERIFY(button->property("enabled").toBool());
        // The caption reads on the accent: black on Cleartree's own blue.
        QCOMPARE(button->property("contentItem").value<QQuickItem *>()->property("color").value<QColor>(),
                 theme.accentForeground());
        QTest::keyClick(window, Qt::Key_Return, Qt::ControlModifier);
        QTRY_COMPARE(backend.changes().size(), 0);
        QTRY_COMPARE(summary->property("text").toString(), QString());
        QVERIFY(backend.draft().isEmpty());
        QTRY_VERIFY(item(window->contentItem(), "noChanges")->property("visible").toBool());
        window->contentItem()->forceActiveFocus();

        auto *recent = item(window->contentItem(), "recentCommits");
        QVERIFY(recent);
        QTRY_COMPARE(recent->property("count").toInt(), 2);
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTest::mouseClick(window, Qt::LeftButton, {}, recent->mapToScene(QPointF(80, 85)).toPoint());
        QTRY_COMPARE(window->property("tab").toInt(), 1);
        QTRY_COMPARE(backend.selectedCommit(), 1);
        QTRY_COMPARE(item(window->contentItem(), "commitSummary")->property("text").toString(), QString("First"));
        QTest::keyClick(window, Qt::Key_1, Qt::ControlModifier);
        backend.selectCommit(0);

        // The lines between the panes, and between the toolbar's buttons,
        // move with the mouse — including several pixels to either side of the
        // 1px line, without triggering the neighbouring toolbar button.
        const auto drag = [&](QQuickItem *pane, qreal offset, qreal by) {
            QVERIFY(QQuickTest::qWaitForPolish(window));
            const QPointF edge = pane->mapToScene(QPointF(pane->width() + offset, pane->height() / 2));
            QTest::mouseMove(window, edge.toPoint());
            QTest::mousePress(window, Qt::LeftButton, {}, edge.toPoint());
            for (int step = 1; step <= 4; ++step)
                QTest::mouseMove(window, (edge + QPointF(by * step / 4, 0)).toPoint());
            QTest::mouseRelease(window, Qt::LeftButton, {}, (edge + QPointF(by, 0)).toPoint());
        };
        auto *leftPane = item(window->contentItem(), "leftPane");
        const qreal leftWidth = leftPane->width();
        drag(leftPane, -5, 60);
        QTRY_COMPARE(leftPane->width(), leftWidth + 60);
        checkButtonInsets();
        drag(leftPane, 6, -30);
        QTRY_COMPARE(leftPane->width(), leftWidth + 30);
        auto *repositoryButton = item(window->contentItem(), "repositoryButton");
        const qreal buttonWidth = repositoryButton->width();
        drag(repositoryButton, -5, -40);
        QTRY_COMPARE(repositoryButton->width(), buttonWidth - 40);
        drag(repositoryButton, 6, 20);
        QTRY_COMPARE(repositoryButton->width(), buttonWidth - 20);
        QVERIFY(!window->findChild<QObject *>("repositories")->property("opened").toBool());
        QVERIFY(!window->findChild<QObject *>("branches")->property("opened").toBool());

        // Stashed changes wait above the commit box; picking one shows it on
        // the right, where it is restored.
        write(repo + "/readme.md", "stash me\n");
        backend.refresh();
        QTRY_COMPARE(backend.changes().size(), 1);
        auto *stashSection = item(window->contentItem(), "stashSection");
        QVERIFY(!stashSection->isVisible());
        QTest::keyClick(window, Qt::Key_S, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(stashSection->isVisible());
        QTRY_COMPARE(backend.changes().size(), 0);
        auto *stashList = item(window->contentItem(), "stashList");
        QTRY_COMPARE(stashList->property("count").toInt(), 1);
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTest::mouseClick(window, Qt::LeftButton, {}, stashList->mapToScene(QPointF(stashList->width() / 2, 20)).toPoint());
        auto *stashPane = item(window->contentItem(), "stashPane");
        QTRY_VERIFY(stashPane->isVisible());
        // Folding the stashes away leaves the stash, and the right side goes
        // back to what it showed before; unfolding them picks one again.
        auto *stashHeader = item(window->contentItem(), "stashHeader");
        auto clickHeader = [&] {
            QVERIFY(QQuickTest::qWaitForPolish(window));
            QTest::mouseClick(window, Qt::LeftButton, {},
                              stashHeader->mapToScene(QPointF(stashHeader->width() / 2, stashHeader->height() / 2)).toPoint());
        };
        clickHeader();
        QTRY_COMPARE(backend.selectedStash(), -1);
        QTRY_VERIFY(!stashPane->isVisible());
        QTRY_VERIFY(item(window->contentItem(), "noChanges")->isVisible());
        clickHeader();
        QTRY_VERIFY(stashList->isVisible());
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTest::mouseClick(window, Qt::LeftButton, {}, stashList->mapToScene(QPointF(stashList->width() / 2, 20)).toPoint());
        QTRY_VERIFY(stashPane->isVisible());
        // Canceling Delete keeps this stash selected and available to restore.
        auto *confirm = window->findChild<QObject *>("confirm");
        auto *drop = item(stashPane, "dropStash");
        auto *restore = item(stashPane, "restoreStash");
        QVERIFY(confirm && drop && restore);
        QTRY_VERIFY(drop->isVisible());
        QTRY_VERIFY(restore->isVisible());
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTest::mouseClick(window, Qt::LeftButton, {}, drop->mapToScene(QPointF(drop->width() / 2, drop->height() / 2)).toPoint());
        QTRY_VERIFY(confirm->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!confirm->property("visible").toBool());
        QCOMPARE(backend.selectedStash(), 0);
        QCOMPARE(backend.stashes().size(), 1);

        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTest::mouseClick(window, Qt::LeftButton, {}, restore->mapToScene(QPointF(restore->width() / 2, restore->height() / 2)).toPoint());
        QTRY_COMPARE(backend.changes().size(), 1);
        QTRY_VERIFY(!stashSection->isVisible());
        QTRY_VERIFY(!stashPane->isVisible());

        // Discarding asks first: Escape keeps the change, Discard sends it to the Trash.
        QTest::keyClick(window, Qt::Key_Backspace, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(confirm->property("opened").toBool());
        // Bare keys belong to the dialog, not the file list behind it, and
        // the dialog starts on Cancel: Space keeps both the tick and the file.
        QCOMPARE(backend.includedCount(), 1);
        QTest::keyClick(window, Qt::Key_Space);
        QTRY_VERIFY(!confirm->property("visible").toBool());
        QCOMPARE(backend.includedCount(), 1);
        QCOMPARE(backend.changes().size(), 1);
        QTest::keyClick(window, Qt::Key_Backspace, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(confirm->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!confirm->property("visible").toBool());
        QCOMPARE(backend.changes().size(), 1);
        QTest::keyClick(window, Qt::Key_Backspace, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(confirm->property("opened").toBool());
        auto *accept = item(confirm->property("footer").value<QQuickItem *>(), "confirmAccept");
        QVERIFY(accept);
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTest::mouseClick(window, Qt::LeftButton, {}, accept->mapToScene(QPointF(accept->width() / 2, accept->height() / 2)).toPoint());
        QTRY_COMPARE(backend.changes().size(), 0);
        QVERIFY(QFileInfo::exists(dir.filePath("trash/readme.md")));
        QTRY_VERIFY(!confirm->property("visible").toBool());

        // History shows it, and the divider between its file list and diff
        // also grabs several pixels to either side of the line.
        QTest::keyClick(window, Qt::Key_2, Qt::ControlModifier);
        auto *history = item(window->contentItem(), "historyList");
        QTRY_COMPARE(history->property("count").toInt(), 2);
        QTRY_COMPARE(item(window->contentItem(), "commitSummary")->property("text").toString(), QString("Greet again"));
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        auto *search = item(window->contentItem(), "historySearch");
        QTRY_VERIFY(search->hasActiveFocus());
        for (const char c : QByteArray("first"))
            QTest::keyClick(window, c);
        QTRY_COMPARE(history->property("count").toInt(), 1);
        QTRY_COMPARE(backend.commitInfo().value("summary").toString(), QString("First"));
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_COMPARE(history->property("count").toInt(), 2);
        QTRY_COMPARE(backend.commitInfo().value("summary").toString(), QString("Greet again"));
        auto *commitFiles = item(window->contentItem(), "commitFiles");
        QVERIFY(commitFiles);
        QTRY_VERIFY(commitFiles->width() > 0);
        const qreal filesWidth = commitFiles->width();
        drag(commitFiles, -5, 40);
        QTRY_COMPARE(commitFiles->width(), filesWidth + 40);
        drag(commitFiles, 6, -20);
        QTRY_COMPARE(commitFiles->width(), filesWidth + 20);

        // Shrinking the window with both dividers moved still leaves room
        // for the diff. Growing it restores the user's widths.
        auto *commitDiff = item(window->contentItem(), "commitDiff");
        QVERIFY(commitDiff);
        auto *copyPath = item(commitDiff, "filePathsButton");
        QVERIFY(copyPath);
        QTRY_VERIFY(copyPath->isVisible());
        // The diff is offset by both split views. A popup's final position
        // in the overlay, not its local position in the diff, sets the blur.
        auto checkBackdrop = [&](QObject *menu) {
            auto *frame = menu->property("background").value<QQuickItem *>();
            QVERIFY(frame);
            auto *source = frame->property("backdrop").value<QQuickItem *>();
            QVERIFY(source);
            QCOMPARE(source, window->property("contentItem").value<QQuickItem *>());
            const QRectF expected = frame->mapRectToItem(source, frame->boundingRect());
            QVERIFY(!expected.isEmpty());
            QCOMPARE(frame->property("backdropRect").toRectF(), expected);
            if (window->rendererInterface()->graphicsApi() != QSGRendererInterface::Software) {
                auto *sample = item(frame, "backdropSample");
                QVERIFY(sample);
                QCOMPARE(sample->property("sourceItem").value<QQuickItem *>(), source);
                QCOMPARE(sample->property("sourceRect").toRectF(), expected);
            }
        };
        for (bool full : {false, true}) {
            if (full)
                QTest::mouseClick(window, Qt::RightButton, {}, commitDiff->mapToScene(QPointF(32, 22)).toPoint());
            else
                QTest::mouseClick(window, Qt::LeftButton, {}, copyPath->mapToScene(QPointF(14, 14)).toPoint());
            auto *paths = commitDiff->findChild<QObject *>("diffPaths");
            QVERIFY(paths);
            QTRY_VERIFY(paths->property("opened").toBool());
            checkBackdrop(paths);
            QTest::keyClick(window, Qt::Key_Down);
            if (full)
                QTest::keyClick(window, Qt::Key_Down);
            QTest::keyClick(window, Qt::Key_Return);
            QTRY_COMPARE(QGuiApplication::clipboard()->text(), full ? repo + "/readme.md" : QString("readme.md"));
            QTRY_VERIFY(!paths->property("visible").toBool());
        }
        const QSize wide = window->size();
        window->resize(900, 520);
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTRY_VERIFY(commitDiff->width() >= 360);
        window->resize(window->minimumSize());
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTRY_VERIFY(commitDiff->width() >= 280);
        QTRY_VERIFY(commitDiff->mapToScene(QPointF(commitDiff->width(), 0)).x() <= window->width());
        window->resize(wide);
        QTRY_COMPARE(leftPane->width(), leftWidth + 30);
        QTRY_COMPARE(commitFiles->width(), filesWidth + 20);
        QTRY_COMPARE(repositoryButton->width(), buttonWidth - 20);

        // The repository and branch lists open from the keyboard, and close on Escape.
        auto *repositories = window->findChild<QObject *>("repositories");
        QTest::keyClick(window, Qt::Key_T, Qt::ControlModifier);
        QTRY_VERIFY(repositories->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!repositories->property("visible").toBool());
        auto *branches = window->findChild<QObject *>("branches");
        QTest::keyClick(window, Qt::Key_B, Qt::ControlModifier);
        QTRY_VERIFY(branches->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!branches->property("visible").toBool());

        // A toolbar button opens its list, and a second click on it closes
        // the list instead of opening it again.
        auto clickCenter = [&](QQuickItem *target) {
            QVERIFY(QQuickTest::qWaitForPolish(window));
            QTest::mouseClick(window, Qt::LeftButton, {},
                              target->mapToScene(QPointF(target->width() / 2, target->height() / 2)).toPoint());
        };
        auto *branchButton = item(window->contentItem(), "branchButton");
        QTest::mouseClick(window, Qt::RightButton, {}, branchButton->mapToScene(QPointF(30, 30)).toPoint());
        auto *branchMenu = window->findChild<QObject *>("branchActions");
        QTRY_VERIFY(branchMenu->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Down);
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(QGuiApplication::clipboard()->text(), backend.branch());
        QTRY_VERIFY(!branchMenu->property("visible").toBool());
        QVERIFY(!branches->property("visible").toBool());

        // The background stays at its hover tint as the list opens. Sample
        // above the icon while the button switches to its open state.
        const auto openFromHover = [&](QQuickItem *target, QObject *popup) {
            QTest::mouseMove(window, target->mapToScene(QPointF(24, 12)).toPoint());
            QTest::qWait(150);
            const auto background = [&] {
                const QImage shot = window->grabWindow();
                const QPointF point = target->mapToScene(QPointF(24, 6));
                return shot.pixelColor((point * shot.devicePixelRatio()).toPoint());
            };
            const QColor before = background();
            clickCenter(target);
            QTRY_VERIFY(popup->property("opened").toBool());
            for (int i = 0; i < 8; ++i) {
                QTest::qWait(16);
                QCOMPARE(background(), before);
            }
        };
        openFromHover(repositoryButton, repositories);
        clickCenter(repositoryButton);
        QTRY_VERIFY(!repositories->property("visible").toBool());
        QTest::qWait(150);
        QVERIFY(!repositories->property("opened").toBool());
        openFromHover(branchButton, branches);
        clickCenter(branchButton);
        QTRY_VERIFY(!branches->property("visible").toBool());
        // With one list open, another button switches to its own list.
        clickCenter(repositoryButton);
        QTRY_VERIFY(repositories->property("opened").toBool());
        clickCenter(branchButton);
        QTRY_VERIFY(branches->property("opened").toBool());
        QTRY_VERIFY(!repositories->property("visible").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!branches->property("visible").toBool());

        // In a worktree, the toolbar still names the repository, and the
        // worktree beside it.
        auto *worktreeButton = item(window->contentItem(), "worktreeButton");
        QTRY_VERIFY(worktreeButton->isVisible());
        QCOMPARE(worktreeButton->property("value").toString(), QString("Main worktree"));
        auto *worktreeList = window->findChild<QObject *>("worktrees");
        openFromHover(worktreeButton, worktreeList);
        clickCenter(worktreeButton);
        QTRY_VERIFY(!worktreeList->property("visible").toBool());
        QTest::qWait(150);
        QVERIFY(!worktreeList->property("opened").toBool());
        backend.openRepository(dir.filePath("repos/project-side"));
        QTRY_COMPARE(worktreeButton->property("value").toString(), QString("project-side"));
        QCOMPARE(repositoryButton->property("value").toString(), QString("project"));
        QTRY_COMPARE(backend.branch(), QString("side"));
        QCOMPARE(backend.repositoryPath(), repo);
        QCOMPARE(names(backend.worktrees()), (QStringList{"project", "project-side"}));
        auto *worktrees = window->findChild<QObject *>("worktrees");
        QTest::keyClick(window, Qt::Key_E, Qt::ControlModifier);
        QTRY_VERIFY(worktrees->property("opened").toBool());
        // It opens on the current worktree; Up reaches the main one.
        QTest::keyClick(window, Qt::Key_Up);
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(backend.currentPath(), repo);
        QTRY_VERIFY(!worktrees->property("visible").toBool());

        // The repository list names repositories only; their worktrees are
        // picked from the toolbar.
        auto *repositoryList = window->findChild<QObject *>("repositories");
        QTest::keyClick(window, Qt::Key_T, Qt::ControlModifier);
        QTRY_VERIFY(repositoryList->property("opened").toBool());
        QStringList listed;
        for (const QVariant &row : repositoryList->property("rows").toList())
            if (!row.toMap().value("header").toBool())
                listed << row.toMap().value("name").toString();
        QCOMPARE(listed, QStringList{"project"});
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!repositoryList->property("visible").toBool());

        // The row menu targets the filtered result without switching to it
        // or dismissing the repository list, even for a click outside the list.
        const QString other = makeRepository(dir.filePath("repos/another"));
        git(other, {"remote", "add", "origin", "git@github.com:acme/another.git"});
        backend.rescan();
        QTRY_VERIFY(names(backend.repositories()).contains("another"));
        QTest::keyClick(window, Qt::Key_T, Qt::ControlModifier);
        QTRY_VERIFY(repositories->property("opened").toBool());
        auto *picker = repositories->property("contentItem").value<QQuickItem *>();
        auto *filter = item(picker, "repositoryFilter");
        QTRY_VERIFY(filter->hasActiveFocus());
        for (const char c : QByteArray("another"))
            QTest::keyClick(window, c);
        QTRY_COMPARE(repositories->property("rows").toList().size(), 2);
        for (bool pinned : {true, false}) {
            QTRY_VERIFY(item(picker, "pin") && item(picker, "pin")->isVisible());
            clickCenter(item(picker, "pin"));
            QTRY_COMPARE(repositories->property("rows").toList().last().toMap().value("pinned").toBool(), pinned);
            QVERIFY(repositories->property("opened").toBool());
            QCOMPARE(backend.currentPath(), repo);
        }
        QTRY_VERIFY(item(picker, "repositoryMore") && item(picker, "repositoryMore")->isVisible());
        auto *menu = window->findChild<QObject *>("repositoryActions");
        QVERIFY(menu);
        clickCenter(item(picker, "repositoryMore"));
        QTRY_VERIFY(menu->property("opened").toBool());
        QCOMPARE(menu->property("folder").toString(), other);
        QVERIFY(repositories->property("opened").toBool());
        auto *actions = menu->property("contentItem").value<QQuickItem *>();
        QVERIFY(actions->mapToScene({}).x() >= picker->mapToScene(QPointF(picker->width(), 0)).x());
        QTest::mouseClick(window, Qt::LeftButton, {},
                          actions->mapToScene(QPointF(50, actions->height() - 17)).toPoint());
        QTRY_COMPARE(QGuiApplication::clipboard()->text(), other);
        QTRY_VERIFY(!menu->property("visible").toBool());
        QVERIFY(repositories->property("opened").toBool());
        QCOMPARE(backend.currentPath(), repo);
        QCOMPARE(filter->property("text").toString(), QString("another"));
        clickCenter(item(picker, "repositoryMore"));
        QTRY_VERIFY(menu->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!menu->property("visible").toBool());
        QVERIFY(repositories->property("opened").toBool());
        QTRY_VERIFY(filter->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!repositories->property("visible").toBool());

        auto *help = window->findChild<QObject *>("help");
        clickCenter(item(window->contentItem(), "shortcutsButton"));
        QTRY_VERIFY(help->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!help->property("visible").toBool());
        QTest::keyClick(window, Qt::Key_F1);
        QTRY_VERIFY(help->property("opened").toBool());
        // A Material popup animates out: `opened` drops at once, `visible` after.
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!help->property("visible").toBool());

        // Settings opens from the gear and from Ctrl+,; it switches the look
        // and lists the searched folders.
        auto *settings = window->findChild<QObject *>("settings");
        auto *gear = item(window->contentItem(), "settingsButton");
        QVERIFY(gear && gear->isVisible());
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTest::mouseClick(window, Qt::LeftButton, {}, gear->mapToScene(QPointF(gear->width() / 2, gear->height() / 2)).toPoint());
        QTRY_VERIFY(settings->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!settings->property("visible").toBool());
        QTest::keyClick(window, Qt::Key_Comma, Qt::ControlModifier);
        QTRY_VERIFY(settings->property("opened").toBool());
        auto *settingsContent = qvariant_cast<QQuickItem *>(settings->property("contentItem"));
        QTRY_COMPARE(item(settingsContent, "folderList")->property("count").toInt(), 1);
        auto *light = item(settingsContent, "appearance-light");
        QVERIFY(light);
        QTRY_VERIFY(light->isVisible() && light->width() > 0);
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTest::mouseClick(window, Qt::LeftButton, {}, light->mapToScene(QPointF(light->width() / 2, light->height() / 2)).toPoint());
        QTRY_COMPARE(theme.mode(), QString("light"));
        QVERIFY(theme.light());
        window->resize(window->minimumSize());
        // The overlay recenters on the next frame, after the resize event.
        auto *cloneOption = item(settingsContent, "source-clone");
        QVERIFY(cloneOption);
        QTRY_VERIFY(cloneOption->mapToScene(QPointF(cloneOption->width(), 0)).x() <= window->width());
        clickCenter(cloneOption);
        QTRY_VERIFY(item(settingsContent, "cloneUrl")->isVisible());
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QVERIFY(settings->property("height").toReal() <= window->height());
        auto *cloneAction = item(settingsContent, "cloneButton");
        QVERIFY(cloneAction);
        QTRY_VERIFY(cloneAction->mapToItem(settingsContent, QPointF(0, cloneAction->height())).y()
                    <= settingsContent->height());
        window->resize(wide);
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!settings->property("visible").toBool());

        // With folders to search, nobody is welcomed; removing the last one
        // asks for another, and adding one closes it.
        auto *welcome = window->findChild<QObject *>("welcome");
        QVERIFY(!welcome->property("visible").toBool());
        backend.removeRoot(dir.filePath("repos"));
        QTRY_VERIFY(welcome->property("opened").toBool());
        // It stays until a folder is added.
        QTest::keyClick(window, Qt::Key_Escape);
        QTest::qWait(300);
        QVERIFY(welcome->property("opened").toBool());
        auto *welcomeContent = qvariant_cast<QQuickItem *>(welcome->property("contentItem"));
        auto *folderPath = item(welcomeContent, "folderPath");
        QVERIFY(folderPath);
        folderPath->forceActiveFocus();
        folderPath->setProperty("text", dir.filePath("missing"));
        QTest::keyClick(window, Qt::Key_Return);
        QVERIFY(backend.roots().isEmpty());
        QVERIFY(welcome->property("opened").toBool());
        folderPath->setProperty("text", dir.filePath("repos"));
        QTest::keyClick(window, Qt::Key_Return);
        QCOMPARE(backend.roots(), QStringList{dir.filePath("repos")});
        QTRY_VERIFY(!welcome->property("visible").toBool());
        // It offers the look too.
        QVERIFY(item(welcomeContent, "appearance-dark"));

        // Or a clone from a URL, into a folder made for it and searched from
        // then on, which closes it too.
        backend.removeRoot(dir.filePath("repos"));
        QTRY_VERIFY(welcome->property("opened").toBool());
        const auto click = [&](QQuickItem *target) {
            QTRY_VERIFY(target->isVisible() && target->width() > 0);
            // A layout moves its items only when the window next polishes,
            // which a slow machine may not have done yet: every click here
            // waits for that, so it lands where the item is now.
            QVERIFY(QQuickTest::qWaitForPolish(window));
            QTest::mouseClick(window, Qt::LeftButton, {},
                              target->mapToScene(QPointF(target->width() / 2, target->height() / 2)).toPoint());
        };
        QVERIFY(!item(welcomeContent, "cloneUrl")->isVisible());
        click(item(welcomeContent, "source-clone"));
        auto *cloneButton = item(welcomeContent, "cloneButton");
        QTRY_VERIFY(item(welcomeContent, "cloneUrl")->isVisible());
        QVERIFY(!folderPath->isVisible());
        QVERIFY(!cloneButton->property("enabled").toBool());
        item(welcomeContent, "cloneUrl")->setProperty("text", QUrl::fromLocalFile(repo).toString());
        QCOMPARE(item(welcomeContent, "cloneName")->property("text").toString(), QString("project"));
        item(welcomeContent, "cloneLocation")->setProperty("text", dir.filePath("cloned"));
        QTRY_VERIFY(cloneButton->property("enabled").toBool());
        QCOMPARE(item(welcomeContent, "clonePlan")->property("text").toString(),
                 QString("Clones into %1").arg(dir.filePath("cloned/project")));
        click(cloneButton);
        // A real clone, which a busy CI machine can take a while over.
        QTRY_VERIFY_WITH_TIMEOUT(!welcome->property("visible").toBool(), 30000);
        QCOMPARE(backend.roots(), QStringList{dir.filePath("cloned")});
        QTRY_COMPARE(backend.currentPath(), dir.filePath("cloned/project"));

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }

private:
    QTemporaryDir m_home;
};

QTEST_MAIN(CleartreeTests)
#include "cleartree_tests.moc"
