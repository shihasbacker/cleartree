#include "backend.h"
#include "portalfilepicker.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QEventLoopLocker>
#include <QFileInfo>
#include <QGuiApplication>
#include <QClipboard>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QtConcurrent>
#include <algorithm>
#include <memory>
#include <optional>

namespace {

// A diff longer than this is cut short: the window lists every line it gets,
// and nobody reviews a hundred thousand lines in a GUI.
constexpr int maxDiffLines = 4000;
constexpr int maxLineLength = 1000;
// Reading stops here, so one enormous file can't fill the memory first.
constexpr qsizetype maxDiffBytes = 8 << 20;
// A repository with more changes than this (an unignored build folder, say)
// lists the first ones; git itself still sees them all.
constexpr int maxChanges = 5000;
constexpr int historyLength = 500;

// Every command gets these first, so paths come back as they are rather
// than quoted and escaped, and nothing is colored. The rest keep a
// repository's own config from running a program while Cleartree only looks
// at it, and every repository found is asked for its status, even one just
// unpacked from an archive. Its config could name a file-system monitor, a
// program to check commit signatures in the log, or one to show a
// submodule's changes.
const QStringList gitPrefix{"-c", "core.quotepath=false", "-c", "color.ui=never", "-c", "core.fsmonitor=false",
                            "-c", "log.showSignature=false", "-c", "diff.submodule=short"};

// The git command in a list of arguments: the first word that is neither an
// option nor the value of a -c before it.
QString commandOf(const QStringList &args) {
    for (qsizetype i = 0; i < args.size(); ++i) {
        if (args[i] == "-c")
            ++i;
        else if (!args[i].startsWith('-'))
            return args[i];
    }
    return {};
}

// What the user asks for may fetch an object a partial clone left on its
// remote, as it would in a terminal. Everything else only looks, and there a
// missing object is an error rather than a fetch: a repository's config can
// make fetching run a program (remote.<name>.uploadpack, say).
QStringList gitArguments(const QStringList &args) {
    static const QStringList acting{"clone", "fetch", "pull", "push", "switch", "restore", "stash"};
    const QString command = commandOf(args);
    const bool looking = !acting.contains(command)
                         || (command == "stash" && args.value(args.indexOf(command) + 1) == "list");
    return gitPrefix + (looking ? QStringList{"--no-lazy-fetch"} : QStringList{}) + args;
}

// A repository's config can name a program to pass files through
// (filter.<driver>.clean, smudge or process) and its .gitattributes can ask
// for it on every file, so status and diff would run it. This lists every
// key, so filtersOff() can find the drivers a repository defines itself; the
// user's own, such as Git LFS's in ~/.gitconfig, stay on. It matches the keys
// itself, since git's --get-regexp skips a name that isn't valid UTF-8.
const QStringList filterQuery{"config", "--show-scope", "-z", "--name-only", "--list"};

bool readsFiles(const QStringList &args) {
    const QString command = commandOf(args);
    return command == "status" || command == "diff";
}

// Key and value pairs that switch those drivers off. They go to git through
// the environment, since a driver's name can hold an "=", which -c would
// split at. A name that isn't valid UTF-8 can't be passed that way, so then
// there is no answer, and the files aren't read at all.
std::optional<QStringList> filtersOff(const QByteArray &config) {
    QSet<QString> drivers;
    const QList<QByteArray> fields = config.split('\0');
    for (qsizetype i = 0; i + 1 < fields.size(); i += 2) {
        const QByteArray &key = fields[i + 1];
        if (fields[i] == "system" || fields[i] == "global" || !key.startsWith("filter."))
            continue;
        const qsizetype dot = key.lastIndexOf('.');
        if (dot <= 6 || !QList<QByteArray>{"clean", "smudge", "process", "required"}.contains(key.mid(dot + 1)))
            continue;
        const QString name = QString::fromUtf8(key.mid(7, dot - 7));
        if (name.toUtf8() != key.mid(7, dot - 7))
            return std::nullopt;
        drivers.insert(name);
    }
    QStringList off;
    for (const QString &driver : std::as_const(drivers))
        off << "filter." + driver + ".clean" << QString() << "filter." + driver + ".smudge" << QString()
            << "filter." + driver + ".process" << QString() << "filter." + driver + ".required" << "false";
    return off;
}

// Only a single-parent tip unreachable from every fetched remote branch can
// be undone. Ignore replacement objects when deciding where to move the ref.
const QStringList localTipArgs{"--no-replace-objects", "rev-list", "--max-count=1", "--parents",
                               "HEAD", "--not", "--remotes", "--"};

bool operationInProgress(const QString &dir) {
    if (dir.isEmpty())
        return true;
    for (const auto *name : {"MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-merge", "rebase-apply",
                             "sequencer", "BISECT_LOG"})
        if (QFileInfo::exists(dir + "/" + name))
            return true;
    return false;
}

// Git must never stop to ask a question nobody can answer: there is no
// terminal behind the window. A command that needs a password fails, and the
// window says why, instead of hanging.
QProcessEnvironment gitEnvironment(const QStringList &config = {}) {
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.insert("GIT_TERMINAL_PROMPT", "0");
    env.insert("GIT_OPTIONAL_LOCKS", "0");
    // Paths are file names, never patterns: discarding a file named "[ab].js"
    // must not also restore a.js and b.js.
    env.insert("GIT_LITERAL_PATHSPECS", "1");
    // GIT_SSH_COMMAND would outrank a GIT_SSH the user set.
    if (!env.contains("GIT_SSH_COMMAND") && !env.contains("GIT_SSH"))
        env.insert("GIT_SSH_COMMAND", "ssh -o BatchMode=yes");
    // Config given this way outranks the repository's own, as -c does.
    int count = env.value("GIT_CONFIG_COUNT").toInt();
    for (qsizetype i = 0; i + 1 < config.size(); i += 2, ++count) {
        env.insert(QString("GIT_CONFIG_KEY_%1").arg(count), config[i]);
        env.insert(QString("GIT_CONFIG_VALUE_%1").arg(count), config[i + 1]);
    }
    if (count > 0)
        env.insert("GIT_CONFIG_COUNT", QString::number(count));
    return env;
}

// For the scanning thread, which has no event loop to wait in.
int runSync(const QString &repo, const QStringList &args, QByteArray *out) {
    QStringList config;
    if (readsFiles(args)) {
        QByteArray filters;
        if (runSync(repo, filterQuery, &filters) != 0)
            return -1;
        const auto off = filtersOff(filters);
        if (!off)
            return -1;
        config = *off;
    }
    QProcess process;
    process.setWorkingDirectory(repo);
    process.setProcessEnvironment(gitEnvironment(config));
    process.start("git", gitArguments(args));
    process.closeWriteChannel();
    if (!process.waitForFinished(60000)) {
        process.kill();
        process.waitForFinished();
        return -1;
    }
    *out = process.readAllStandardOutput();
    return process.exitStatus() == QProcess::NormalExit ? process.exitCode() : -1;
}

// One letter for how a file changed: Modified, Added, Deleted, Renamed, or
// U for a merge conflict still to resolve.
QString statusLetter(QChar index, QChar worktree) {
    if (index == 'R' || worktree == 'R')
        return "R";
    if (index == 'A' || index == 'C')
        return "A";
    if (index == 'D' || worktree == 'D')
        return "D";
    return "M";
}

QString clip(const QString &line) {
    return line.size() > maxLineLength ? line.left(maxLineLength) + QStringLiteral("…") : line;
}

// Find the highest scoring sequence of matches without reordering either
// side. Use it first to align related lines, then to align their tokens.
using Matches = QList<QPair<int, int>>;

template<typename Similarity>
Matches align(int n, int m, Similarity similarity) {
    QList<int> scores((n + 1) * (m + 1), 0);
    auto score = [&](int i, int j) -> int & { return scores[i * (m + 1) + j]; };
    for (int i = n - 1; i >= 0; --i) {
        for (int j = m - 1; j >= 0; --j) {
            score(i, j) = std::max({score(i + 1, j), score(i, j + 1),
                                    similarity(i, j) + score(i + 1, j + 1)});
        }
    }

    Matches matches;
    for (int i = 0, j = 0; i < n && j < m;) {
        if (score(i, j) == score(i + 1, j))
            ++i;
        else if (score(i, j) == score(i, j + 1))
            ++j;
        else
            matches.append({i++, j++});
    }
    return matches;
}

struct DiffWords {
    int row;
    QStringList tokens;
    QList<int> offsets;
    QSet<QString> identifiers;
    QString firstIdentifier;
};

// Store start/length pairs in QString's UTF-16 units, as used by Qt's text
// layout. Consecutive unmatched tokens share one background.
void markSpans(QVariantList &lines, const DiffWords &words, const Matches &matches, bool removed) {
    QVariantList spans;
    int start = 0;
    for (const auto &match : matches) {
        const int index = removed ? match.first : match.second;
        if (index > start)
            spans << words.offsets[start] << words.offsets[index] - words.offsets[start];
        start = index + 1;
    }
    if (!spans.isEmpty()) {
        auto row = lines[words.row].toMap();
        row.insert("spans", spans);
        lines[words.row] = row;
    }
}

void markChangedWords(QVariantList &lines, int first, int split, int end, int &remainingTokens) {
    // Limit quadratic work on large rewrites and generated code. The normal
    // red and green backgrounds still apply when we skip word comparisons.
    if (split == end || end - first > 100 || remainingTokens <= 0)
        return;

    static const QRegularExpression word(R"([\p{L}\p{M}\p{N}_]+|\s+|\X)");
    QList<DiffWords> old, now;
    int budget = 768;
    for (int i = first; i < end; ++i) {
        const auto line = lines[i].toMap();
        if (line.value("k") == "\\")
            continue;
        const QString text = line.value("t").toString();
        DiffWords words;
        words.row = i;
        for (auto it = word.globalMatch(text); it.hasNext();) {
            if (--budget < 0 || --remainingTokens < 0)
                return;
            const auto match = it.next();
            const QString token = match.captured();
            words.offsets.append(match.capturedStart());
            words.tokens.append(token);
            if (token.front().isLetterOrNumber() || token.front() == '_') {
                if (words.identifiers.isEmpty())
                    words.firstIdentifier = token;
                words.identifiers.insert(token);
            }
        }
        words.offsets.append(text.size());
        if (!words.identifiers.isEmpty())
            (i < split ? old : now).append(std::move(words));
    }

    // Ignore whitespace and punctuation when pairing lines. A matching
    // leading identifier is a useful tie-breaker for assignments.
    const auto pairs = align(old.size(), now.size(), [&](int i, int j) {
        const auto &a = old[i].identifiers;
        const auto &b = now[j].identifiers;
        int shared = 0;
        for (const auto &id : a)
            shared += b.contains(id);
        if (!shared)
            return 0;
        return int(100 * shared / (a.size() + b.size())) +
               (old[i].firstIdentifier == now[j].firstIdentifier ? 10 : 0);
    });
    for (const auto &[i, j] : pairs) {
        const auto &a = old[i];
        const auto &b = now[j];
        auto matches = align(a.tokens.size(), b.tokens.size(), [&](int x, int y) {
            if (a.tokens[x] != b.tokens[y])
                return 0;
            return a.identifiers.contains(a.tokens[x]) ? 4 : 1;
        });
        matches.append({a.tokens.size(), b.tokens.size()}); // Include any trailing edit.
        markSpans(lines, a, matches, true);
        markSpans(lines, b, matches, false);
    }
}

// When a worktree was last used: the newest of its HEAD, index and HEAD
// log, which git touches on every checkout, commit, stage and pull.
qint64 lastUsed(const QString &worktree) {
    QString gitDir = worktree + "/.git";
    QFile link(gitDir);
    if (QFileInfo(gitDir).isFile() && link.open(QIODevice::ReadOnly)) {
        const QByteArray line = link.readLine().trimmed();
        if (line.startsWith("gitdir: "))
            gitDir = QDir(worktree).absoluteFilePath(QString::fromUtf8(line.mid(8)));
    }
    qint64 newest = 0;
    for (const char *name : {"HEAD", "index", "logs/HEAD"}) {
        const QFileInfo file(gitDir + "/" + name);
        if (file.exists())
            newest = std::max(newest, file.lastModified().toSecsSinceEpoch());
    }
    return newest;
}

} // namespace

Backend::Backend(const QStringList &roots, const QString &settingsPath, QObject *parent)
    : QObject(parent), m_roots(roots), m_settingsPath(settingsPath),
      m_trash([](const QString &path) { return QFile::moveToTrash(path); }) {
    if (m_settingsPath.isEmpty())
        m_settingsPath = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
                         + "/cleartree/settings.json";

    m_saveDraft.setSingleShot(true);
    m_saveDraft.setInterval(300);
    connect(&m_saveDraft, &QTimer::timeout, this, &Backend::saveDraft);

    QFile settings(m_settingsPath);
    if (settings.open(QIODevice::ReadOnly)) {
        const QJsonObject saved = QJsonDocument::fromJson(settings.readAll()).object();
        m_requestedPath = saved.value("last").toString();
        for (const QJsonValue &path : saved.value("pinned").toArray())
            m_pinned << path.toString();
        // Folders passed in (tests) win over the saved ones. With neither,
        // there are none, and the window asks for one.
        if (saved.contains("folders")) {
            m_rootsChosen = true;
            if (m_roots.isEmpty())
                for (const QJsonValue &path : saved.value("folders").toArray())
                    m_roots << path.toString();
        }
    }

    // Many repositories report their status at nearly the same moment; the
    // list is published once they settle rather than once per repository.
    m_publishRepositories.setSingleShot(true);
    m_publishRepositories.setInterval(120);
    connect(&m_publishRepositories, &QTimer::timeout, this, &Backend::publishRepositories);

    connect(&m_scan, &QFutureWatcher<QVariantList>::finished, this, [this] {
        m_allRepositories = m_scan.result();
        m_scanning = false;
        if (m_rescanAgain) {
            m_rescanAgain = false;
            rescan();
            return;
        }
        publishRepositories();
        emit scanningChanged();
        if (m_currentPath.isEmpty()) {
            // The last one opened, else the first in the list, else the
            // first found at all.
            QString pick;
            for (const QVariant &entry : std::as_const(m_allRepositories))
                if (entry.toMap().value("path").toString() == m_requestedPath)
                    pick = m_requestedPath;
            if (pick.isEmpty() && !m_repositories.isEmpty())
                pick = m_repositories.constFirst().toMap().value("path").toString();
            if (pick.isEmpty() && !m_allRepositories.isEmpty())
                pick = m_allRepositories.constFirst().toMap().value("path").toString();
            if (!pick.isEmpty())
                openRepository(pick);
        }
        refreshRepositoryStatuses();
    });
    connect(&m_statuses, &QFutureWatcher<QPair<QString, Status>>::resultReadyAt, this, [this](int index) {
        const auto result = m_statuses.resultAt(index);
        updateRepositoryEntry(result.first, result.second);
    });

    setFilePicker(new PortalFilePicker(this));
    rescan();
}

Backend::~Backend() {
    if (m_saveDraft.isActive())
        saveDraft();
    if (m_log)
        m_log->kill();
    // The app quits only once every git command is done (each holds the event
    // loop open), so this only waits when a test drops a Backend mid-command.
    if (m_clone) {
        m_clone->disconnect(this);
        m_clone->terminate();
        m_clone->waitForFinished(5000);
    }
    m_scan.waitForFinished();
    m_statuses.cancel();
    m_statuses.waitForFinished();
    for (QProcess *process : findChildren<QProcess *>()) {
        process->disconnect(this);
        process->waitForFinished(30000);
    }
}

QString Backend::currentName() const {
    return m_currentPath.isEmpty() ? QString() : QFileInfo(m_currentPath).fileName();
}

QVariantList Backend::worktrees() const {
    QVariantList result;
    if (m_repositoryPath.isEmpty())
        return result;
    for (const QVariant &entry : std::as_const(m_allRepositories)) {
        const QVariantMap map = entry.toMap();
        if (map.value("path").toString() == m_repositoryPath || map.value("parentPath").toString() == m_repositoryPath)
            result << map;
    }
    return result;
}

int Backend::includedCount() const {
    return int(std::count_if(m_changes.cbegin(), m_changes.cend(),
                             [](const QVariant &change) { return change.toMap().value("included").toBool(); }));
}

// Repositories -----------------------------------------------------------

QVariantList Backend::scanRoots(const QStringList &roots) {
    struct Found {
        QString path, group;
    };
    QList<Found> found;
    for (const QString &root : roots) {
        const QString rootPath = QDir(root).absolutePath();
        const QDir above = QFileInfo(rootPath).dir();
        // Deep enough for ~/Documents/work/clients/<repo>, and it stops
        // at a repository: what is inside one belongs to it.
        std::function<void(const QString &, int)> walk = [&](const QString &dir, int depth) {
            if (QFileInfo(dir + "/.git").isDir()) {
                found.append({dir, above.relativeFilePath(QFileInfo(dir).path())});
                return;
            }
            if (depth >= 6)
                return;
            const auto entries = QDir(dir).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks);
            for (const QFileInfo &entry : entries) {
                const QString name = entry.fileName();
                if (name.startsWith('.') || name == "node_modules")
                    continue;
                walk(entry.absoluteFilePath(), depth + 1);
            }
        };
        walk(rootPath, 0);
    }
    // Each repository's GitHub owner names its group; those on GitHub come
    // first, owner by owner, and the rest after them.
    QHash<QString, QString> owners;
    for (const Found &repo : std::as_const(found)) {
        QByteArray config;
        runSync(repo.path, {"config", "--get-regexp", "^remote\\..*\\.url$"}, &config);
        owners.insert(repo.path, githubOwner(config));
    }
    std::sort(found.begin(), found.end(), [&owners](const Found &a, const Found &b) {
        const QString ownerA = owners.value(a.path), ownerB = owners.value(b.path);
        if (ownerA.isEmpty() != ownerB.isEmpty())
            return !ownerA.isEmpty();
        if (const int owner = ownerA.compare(ownerB, Qt::CaseInsensitive); owner != 0)
            return owner < 0;
        return QFileInfo(a.path).fileName().compare(QFileInfo(b.path).fileName(), Qt::CaseInsensitive) < 0;
    });

    QVariantList repositories;
    auto entry = [](const QString &path, const QString &owner, const QString &folder, bool worktree,
                    const QString &parent) {
        return QVariantMap{{"path", path},         {"name", QFileInfo(path).fileName()},
                           {"group", owner},       {"github", !owner.isEmpty()},
                           {"folder", folder},     {"pinned", false},
                           {"worktree", worktree}, {"parentPath", parent},
                           {"branch", QString()},  {"ahead", 0},
                           {"behind", 0},          {"changes", 0},
                           {"known", false}};
    };
    for (const Found &repo : std::as_const(found)) {
        const QString owner = owners.value(repo.path);
        repositories << entry(repo.path, owner, repo.group, false, QString());
        // Its worktrees, wherever they are on disk, follow it in the list.
        QByteArray out;
        if (runSync(repo.path, {"worktree", "list", "--porcelain"}, &out) != 0)
            continue;
        // The most recently used first, so the list can show only those.
        QList<QPair<qint64, QString>> worktrees;
        bool first = true;
        for (const QByteArray &line : out.split('\n')) {
            if (!line.startsWith("worktree "))
                continue;
            const QString path = QDir::cleanPath(QString::fromUtf8(line.mid(9)));
            if (first) {
                first = false;
                continue;
            }
            if (QFileInfo(path).isDir())
                worktrees.append({lastUsed(path), path});
        }
        std::stable_sort(worktrees.begin(), worktrees.end(),
                         [](const auto &a, const auto &b) { return a.first > b.first; });
        for (const auto &[used, path] : std::as_const(worktrees)) {
            QVariantMap worktree = entry(path, owner, repo.group, true, repo.path);
            worktree["used"] = used;
            repositories << worktree;
        }
    }
    return repositories;
}

QString Backend::withoutCredentials(QString text) {
    static const QRegularExpression credentials(R"((https?://)[^/\s]+@)", QRegularExpression::CaseInsensitiveOption);
    return text.replace(credentials, "\\1");
}

QString Backend::githubOwner(const QByteArray &remoteConfig) {
    // git@github.com:owner/repo.git, https://github.com/owner/repo,
    // ssh://git@github.com/owner/repo, with or without credentials; github.com
    // must be the host, not a part of another one or of the path.
    static const QRegularExpression github("^(?:[a-z][a-z0-9+.-]*://)?(?:[^@/\\s]+@)?github\\.com(?::\\d+)?[:/]+([^/\\s]+)/",
                                           QRegularExpression::CaseInsensitiveOption);
    QString first;
    for (const QString &line : QString::fromUtf8(remoteConfig).split('\n', Qt::SkipEmptyParts)) {
        const auto match = github.match(line.section(' ', 1));
        if (!match.hasMatch())
            continue;
        if (line.startsWith("remote.origin.url "))
            return match.captured(1);
        if (first.isEmpty())
            first = match.captured(1);
    }
    return first;
}

void Backend::publishRepositories() {
    QVariantList visible;
    for (const QVariant &entry : std::as_const(m_allRepositories)) {
        QVariantMap map = entry.toMap();
        const QString owner = map.value("worktree").toBool() ? map.value("parentPath").toString()
                                                              : map.value("path").toString();
        map["pinned"] = m_pinned.contains(owner);
        if (m_showAll || map.value("github").toBool() || map.value("pinned").toBool())
            visible << map;
    }
    // Keep each owner's repositories together, pins first. Worktrees inherit
    // their parent's pin, so the stable sort keeps them beside it.
    std::stable_sort(visible.begin(), visible.end(), [](const QVariant &a, const QVariant &b) {
        const auto left = a.toMap(), right = b.toMap();
        const auto owner = left.value("group").toString(), other = right.value("group").toString();
        if (owner.isEmpty() != other.isEmpty())
            return !owner.isEmpty();
        if (const int order = owner.compare(other, Qt::CaseInsensitive); order != 0)
            return order < 0;
        return left.value("pinned").toBool() && !right.value("pinned").toBool();
    });
    m_repositories = visible;
    emit repositoriesChanged();
    emit worktreesChanged();
}

int Backend::hiddenCount() const {
    int hidden = 0;
    for (const QVariant &entry : std::as_const(m_allRepositories)) {
        const QVariantMap map = entry.toMap();
        if (!map.value("worktree").toBool() && !map.value("github").toBool()
            && !m_pinned.contains(map.value("path").toString()))
            ++hidden;
    }
    return hidden;
}

void Backend::setShowAll(bool showAll) {
    if (m_showAll == showAll)
        return;
    m_showAll = showAll;
    publishRepositories();
}

void Backend::setPinned(const QString &path, bool pinned) {
    if (pinned == m_pinned.contains(path))
        return;
    if (pinned)
        m_pinned << path;
    else
        m_pinned.removeAll(path);
    saveSettings();
    publishRepositories();
}

void Backend::rescan() {
    if (m_scanning) {
        m_rescanAgain = true;
        return;
    }
    m_scanning = true;
    emit scanningChanged();
    m_scan.setFuture(QtConcurrent::run(&Backend::scanRoots, m_roots));
}

QString Backend::expandPath(const QString &path) {
    QString local = path.trimmed();
    if (local.startsWith("file:"))
        local = QUrl(local).toLocalFile();
    if (local == "~" || local.startsWith("~/"))
        local = QDir::homePath() + local.mid(1);
    if (local.isEmpty())
        return {};
    return QDir::cleanPath(QFileInfo(local).absoluteFilePath());
}

bool Backend::searched(const QString &path) const {
    return std::any_of(m_roots.cbegin(), m_roots.cend(), [&path](const QString &root) {
        return path == root || path.startsWith(root.endsWith('/') ? root : root + '/');
    });
}

bool Backend::addRoot(const QString &path) {
    const QString local = expandPath(path);
    if (local.isEmpty() || !QFileInfo(local).isDir())
        return false;
    if (m_roots.contains(local))
        return false;
    m_roots << local;
    m_rootsChosen = true;
    emit rootsChanged();
    saveSettings();
    rescan();
    return true;
}

void Backend::removeRoot(const QString &path) {
    if (!m_roots.removeAll(path))
        return;
    m_rootsChosen = true;
    emit rootsChanged();
    saveSettings();
    rescan();
}

void Backend::setFilePicker(FilePicker *picker) {
    if (m_filePicker)
        m_filePicker->deleteLater();
    m_filePicker = picker;
    m_filePicker->setParent(this);
    connect(m_filePicker, &FilePicker::failed, this, &Backend::folderPickFailed);
    connect(m_filePicker, &FilePicker::folderSelected, this, [this](const QUrl &url) {
        const QString path = url.toLocalFile();
        if (m_pickingCloneLocation) {
            emit cloneLocationPicked(QDir::cleanPath(path));
            return;
        }
        if (!addRoot(path))
            emit folderPickFailed(m_roots.contains(QDir::cleanPath(path)) ? tr("That folder is already in the list")
                                                                         : tr("No such folder"));
    });
}

void Backend::browseFolder() {
    m_pickingCloneLocation = false;
    m_filePicker->pickFolder(tr("Add a folder"));
}

// Cloning ----------------------------------------------------------------

QString Backend::repositoryName(const QString &url) {
    // What git clone names the folder: the last part of the URL, without a
    // trailing slash, ".git" or "/.git".
    QString name = url.trimmed();
    while (name.endsWith('/'))
        name.chop(1);
    if (name.endsWith("/.git"))
        name.chop(5);
    if (name.endsWith(".git"))
        name.chop(4);
    while (name.endsWith('/'))
        name.chop(1);
    name = name.section(QRegularExpression("[/:]"), -1);
    return name == "." || name == ".." ? QString() : name;
}

QString Backend::defaultCloneLocation() const {
    return m_roots.isEmpty() ? QDir::homePath() + "/Code" : m_roots.constFirst();
}

QVariantMap Backend::clonePlan(const QString &url, const QString &location, const QString &name) const {
    // https://, ssh://, git://, file:// or scp-like user@host:path.
    // Neither a user nor a host starts with "-", which ssh would read as an option.
    static const QRegularExpression remote(
        "^(?:(?:https?|ssh|git|file)://(?![^\\s/]*@-)[^\\s-]\\S*|\\w[\\w.-]*@\\w[\\w.-]*:\\S+)$");
    const QString cleanName = name.trimmed();
    const QString parent = expandPath(location);
    const QString target = parent.isEmpty() || cleanName.isEmpty() ? QString() : QDir(parent).filePath(cleanName);
    QString problem;
    if (url.trimmed().isEmpty())
        problem = tr("Enter the repository's URL");
    else if (!remote.match(url.trimmed()).hasMatch())
        problem = tr("Use an HTTPS or SSH URL, like git@github.com:owner/repo.git");
    else if (parent.isEmpty())
        problem = tr("Choose where to put it");
    else if (cleanName.isEmpty())
        problem = tr("Name the folder");
    else if (cleanName.contains('/') || cleanName == "." || cleanName == "..")
        problem = tr("A folder name can't contain /");
    else if (QFileInfo(parent).exists() && !QFileInfo(parent).isDir())
        problem = tr("%1 is a file, not a folder").arg(parent);
    else if (QFileInfo(target).exists() && !QDir(target).isEmpty())
        problem = tr("%1 already exists").arg(target);
    return {{"target", target},
            {"location", parent},
            {"addsFolder", !parent.isEmpty() && !searched(parent)},
            {"problem", problem}};
}

void Backend::cloneRepository(const QString &url, const QString &location, const QString &name) {
    if (m_clone)
        return;
    const QVariantMap plan = clonePlan(url, location, name);
    if (const QString problem = plan.value("problem").toString(); !problem.isEmpty()) {
        emit cloneFailed(problem);
        return;
    }
    const QString parent = plan.value("location").toString();
    const QString target = plan.value("target").toString();
    const bool addsFolder = plan.value("addsFolder").toBool();
    if (!QDir().mkpath(parent)) {
        emit cloneFailed(tr("Couldn't make the folder %1").arg(parent));
        return;
    }

    m_clone = new QProcess(this);
    m_cloneCancelled = false;
    m_cloneProgress.clear();
    m_clone->setWorkingDirectory(parent);
    m_clone->setProcessEnvironment(gitEnvironment());
    // Progress arrives on stderr as lines git rewrites with \r; the last one
    // is shown, and the rest kept for a failure's message.
    auto errors = std::make_shared<QByteArray>();
    connect(m_clone, &QProcess::readyReadStandardError, this, [this, errors] {
        const QByteArray chunk = m_clone->readAllStandardError();
        errors->append(chunk);
        if (errors->size() > 64000)
            errors->remove(0, errors->size() - 64000);
        const auto lines = QString::fromUtf8(chunk).split(QRegularExpression("[\\r\\n]"), Qt::SkipEmptyParts);
        for (auto it = lines.crbegin(); it != lines.crend(); ++it) {
            const QString line = withoutCredentials(it->trimmed());
            if (line.isEmpty())
                continue;
            if (line != m_cloneProgress) {
                m_cloneProgress = line;
                emit cloneProgressChanged();
            }
            break;
        }
    });
    auto locker = std::make_shared<QEventLoopLocker>();
    auto finish = [this, errors, locker, target, parent, url, addsFolder](int code) {
        QProcess *process = m_clone;
        m_clone = nullptr;
        process->deleteLater();
        m_cloneProgress.clear();
        emit cloneProgressChanged();
        emit cloningChanged();
        if (m_cloneCancelled)
            return;
        if (code != 0) {
            // git's own words, without the progress lines before them.
            QStringList message;
            for (const QString &line : QString::fromUtf8(*errors).split(QRegularExpression("[\\r\\n]"), Qt::SkipEmptyParts))
                if (!line.startsWith("Cloning into") && !line.contains('%'))
                    message << line.trimmed();
            QString text = withoutCredentials(message.join('\n').trimmed());
            if (text.isEmpty())
                text = tr("git clone failed");
            emit cloneFailed(text.size() > 2000 ? text.left(2000) + QStringLiteral("…") : text);
            return;
        }
        // A repository not on GitHub is kept in the list, so it shows.
        if (githubOwner("remote.origin.url " + url.toUtf8()).isEmpty() && !m_pinned.contains(target))
            m_pinned << target;
        if (addsFolder) {
            m_roots << parent;
            m_rootsChosen = true;
            emit rootsChanged();
        }
        openRepository(target);
        saveSettings();
        rescan();
        emit cloned(target);
    };
    connect(m_clone, &QProcess::finished, this, [finish](int code, QProcess::ExitStatus status) {
        finish(status == QProcess::NormalExit ? code : -1);
    });
    connect(m_clone, &QProcess::errorOccurred, this, [this, finish, errors](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        errors->append("git could not be started. Is it installed?");
        finish(-1);
    });
    emit cloningChanged();
    m_clone->start("git", gitArguments({"clone", "--progress", "--", url.trimmed(), target}));
    m_clone->closeWriteChannel();
}

void Backend::cancelClone() {
    if (!m_clone)
        return;
    m_cloneCancelled = true;
    // SIGTERM, so git deletes the folder it was filling.
    m_clone->terminate();
}

void Backend::browseCloneLocation() {
    m_pickingCloneLocation = true;
    m_filePicker->pickFolder(tr("Choose where to clone"));
}

void Backend::refreshRepositoryStatuses() {
    QStringList paths;
    for (const QVariant &entry : std::as_const(m_allRepositories))
        paths << entry.toMap().value("path").toString();
    m_statuses.setFuture(QtConcurrent::mapped(paths, [](const QString &path) {
        QByteArray out;
        Status status;
        if (runSync(path, {"status", "--porcelain=v2", "--branch", "-z", "--ignore-submodules=dirty"}, &out) == 0)
            status = parseStatus(out);
        return qMakePair(path, status);
    }));
}

void Backend::updateRepositoryEntry(const QString &path, const Status &status) {
    for (QVariant &entry : m_allRepositories) {
        QVariantMap map = entry.toMap();
        if (map.value("path").toString() != path)
            continue;
        map["branch"] = status.detached ? QString() : status.branch;
        map["ahead"] = status.ahead;
        map["behind"] = status.behind;
        map["changes"] = int(status.changes.size());
        map["known"] = true;
        entry = map;
        m_publishRepositories.start();
        return;
    }
}

void Backend::openRepository(const QString &path) {
    const QString clean = QDir::cleanPath(path);
    if (clean == m_currentPath) {
        refresh();
        return;
    }
    ++m_historyGeneration;
    if (m_log)
        m_log->kill();
    setSearching(false);
    m_historyQuery.clear();
    emit historyQueryChanged();
    loadDraft({});
    m_currentPath = clean;
    m_workTreeChecked = false;
    ++m_statusGeneration;
    m_branch.clear();
    m_head.clear();
    m_conflicts.clear();
    m_operationPending = false;
    m_undoableCommit.clear();
    m_gitDir.clear();
    m_upstream.clear();
    m_remote.clear();
    m_detached = m_unborn = false;
    m_ahead = m_behind = 0;
    m_lastFetched = 0;
    m_branches.clear();
    m_changes.clear();
    m_excluded.clear();
    m_selectedChange = -1;
    m_selectedChangePath.clear();
    m_diff.clear();
    m_diffNote.clear();
    m_commits.clear();
    m_commitsFiltered = false;
    m_selectedCommit = -1;
    m_selectedCommitSha.clear();
    m_commitInfo.clear();
    m_commitFiles.clear();
    m_selectedCommitFile = -1;
    m_commitDiff.clear();
    m_commitDiffNote.clear();
    m_stashes.clear();
    m_selectedStash = -1;
    m_selectedStashSha.clear();
    m_stashInfo.clear();
    m_stashFiles.clear();
    m_selectedStashFile = -1;
    m_stashDiff.clear();
    m_stashDiffNote.clear();
    m_error.clear();
    emit stashesChanged();
    emit selectedStashChanged();
    emit stashInfoChanged();
    emit stashDiffChanged();
    emit currentChanged();
    emit statusChanged();
    emit branchesChanged();
    emit changesChanged();
    emit selectedChangeChanged();
    emit diffChanged();
    emit commitsChanged();
    emit selectedCommitChanged();
    emit commitInfoChanged();
    emit commitDiffChanged();
    emit errorChanged();
    saveSettings();
    refresh();
}

void Backend::saveSettings() const {
    QDir().mkpath(QFileInfo(m_settingsPath).path());
    QSaveFile file(m_settingsPath);
    file.setDirectWriteFallback(false);
    if (file.open(QIODevice::WriteOnly)) {
        QJsonObject saved{{"last", m_currentPath}, {"pinned", QJsonArray::fromStringList(m_pinned)}};
        if (m_rootsChosen)
            saved.insert("folders", QJsonArray::fromStringList(m_roots));
        file.write(QJsonDocument(saved).toJson());
        file.commit();
    }
}

// Status and changes -----------------------------------------------------

Backend::Status Backend::parseStatus(const QByteArray &porcelainV2) {
    Status status;
    const QList<QByteArray> records = porcelainV2.split('\0');
    for (int i = 0; i < records.size(); ++i) {
        const QString record = QString::fromUtf8(records[i]);
        if (record.isEmpty())
            continue;
        if (record.startsWith("# branch.oid ")) {
            status.unborn = record.endsWith("(initial)");
            if (!status.unborn)
                status.head = record.mid(13);
        } else if (record.startsWith("# branch.head ")) {
            const QString head = record.mid(14);
            status.detached = head == "(detached)";
            status.branch = status.detached ? QString() : head;
        } else if (record.startsWith("# branch.upstream ")) {
            status.upstream = record.mid(18);
        } else if (record.startsWith("# branch.ab ")) {
            const QStringList ab = record.mid(12).split(' ');
            if (ab.size() == 2) {
                status.ahead = ab[0].mid(1).toInt();
                status.behind = ab[1].mid(1).toInt();
            }
        } else if (record.startsWith("u ")) {
            // Count unmerged paths even past the normal file list limit.
            const QString path = record.section(' ', 10);
            status.conflicts << path;
            if (status.changes.size() < maxChanges)
                status.changes << QVariantMap{{"path", path}, {"status", "U"}, {"oldPath", QString()}, {"untracked", false}};
        } else if (status.changes.size() < maxChanges) {
            QVariantMap change;
            const QChar kind = record[0];
            if (kind == '1' && record.size() > 3) {
                change = {{"path", record.section(' ', 8)}, {"status", statusLetter(record[2], record[3])}};
            } else if (kind == '2' && record.size() > 3) {
                change = {{"path", record.section(' ', 9)},
                          {"oldPath", i + 1 < records.size() ? QString::fromUtf8(records[++i]) : QString()},
                          {"status", "R"}};
            } else if (kind == '?') {
                change = {{"path", record.mid(2)}, {"status", "A"}, {"untracked", true}};
            }
            if (!change.isEmpty()) {
                if (!change.contains("oldPath"))
                    change["oldPath"] = QString();
                change["untracked"] = change.value("untracked").toBool();
                status.changes << change;
            }
        } else if (record[0] == '2') {
            ++i;
        }
    }
    return status;
}

void Backend::refresh() {
    if (!m_currentPath.isEmpty())
        loadStatus();
}

// What the window knew about the open repository's files and branch, gone,
// so nothing offers to act on them.
void Backend::forgetStatus() {
    m_branch.clear();
    m_head.clear();
    m_conflicts.clear();
    m_operationPending = false;
    m_undoableCommit.clear();
    m_upstream.clear();
    m_remote.clear();
    m_detached = m_unborn = false;
    m_ahead = m_behind = 0;
    m_changes.clear();
    m_selectedChange = -1;
    m_selectedChangePath.clear();
    m_diff.clear();
    m_diffNote.clear();
    emit statusChanged();
    emit changesChanged();
    emit selectedChangeChanged();
    emit diffChanged();
}

void Backend::loadStatus() {
    const int generation = ++m_statusGeneration;
    const QString repo = m_currentPath;
    auto pending = std::make_shared<int>(4);
    auto localTip = std::make_shared<QString>();
    auto status = std::make_shared<Status>();
    auto statusError = std::make_shared<QString>();
    auto remotes = std::make_shared<QStringList>();
    auto gitDirs = std::make_shared<QStringList>();

    auto finish = [this, generation, repo, pending, status, statusError, remotes, gitDirs, localTip] {
        if (--*pending > 0 || generation != m_statusGeneration || repo != m_currentPath)
            return;
        if (!statusError->isEmpty()) {
            fail(*statusError);
            return;
        }
        // A repository's config can set its files somewhere else entirely
        // (core.worktree). Then discarding, stashing or pulling would change
        // files outside the folder the window shows, so it isn't opened.
        const QString workTree = QFileInfo(gitDirs->value(2)).canonicalFilePath();
        m_workTreeChecked = !workTree.isEmpty() && workTree == QFileInfo(repo).canonicalFilePath();
        if (!m_workTreeChecked) {
            forgetStatus();
            fail(workTree.isEmpty()
                     ? tr("Cleartree couldn't tell where this repository's files are, so it won't open it.")
                     : tr("This repository's files are kept outside its folder, in %1, so Cleartree won't open it.")
                           .arg(gitDirs->value(2)));
            return;
        }
        if (m_branch != status->branch)
            loadDraft(status->branch);
        m_branch = status->branch;
        m_head = status->head;
        m_conflicts = status->conflicts;
        m_gitDir = gitDirs->value(0);
        m_operationPending = operationInProgress(m_gitDir);
        m_undoableCommit = m_conflicts.isEmpty() && !m_branch.isEmpty() && *localTip == m_head && !m_operationPending
                            ? m_head : QString();
        m_upstream = status->upstream;
        m_detached = status->detached;
        m_unborn = status->unborn;
        m_ahead = status->ahead;
        m_behind = status->behind;
        m_remote = !m_upstream.isEmpty() ? m_upstream.section('/', 0, 0)
                   : remotes->contains("origin") ? QString("origin")
                   : remotes->isEmpty()          ? QString()
                                                 : remotes->constFirst();
        // FETCH_HEAD is rewritten by every fetch, so its age is when the
        // repository last heard from its remote.
        // The common git directory is the main repository's .git, which
        // names the repository even from inside one of its worktrees.
        QString repositoryPath = repo;
        if (gitDirs->size() >= 2) {
            const QFileInfo common(QDir::cleanPath(QDir(repo).absoluteFilePath(gitDirs->at(1))));
            if (common.fileName() == ".git")
                repositoryPath = common.path();
        }
        if (repositoryPath != m_repositoryPath) {
            m_repositoryPath = repositoryPath;
            emit worktreesChanged();
        }
        m_lastFetched = 0;
        for (const QString &dir : gitDirs->mid(0, 2)) {
            const QFileInfo fetchHead(QDir(repo).absoluteFilePath(dir) + "/FETCH_HEAD");
            if (fetchHead.exists())
                m_lastFetched = std::max(m_lastFetched, fetchHead.lastModified().toMSecsSinceEpoch());
        }
        emit statusChanged();

        QVariantList changes;
        for (QVariant change : std::as_const(status->changes)) {
            QVariantMap map = change.toMap();
            map["included"] = !m_excluded.contains(map.value("path").toString());
            changes << map;
        }
        // The selection follows its file, and is never past the list's end
        // when the list is announced.
        int selected = -1;
        for (int i = 0; i < changes.size(); ++i)
            if (changes[i].toMap().value("path").toString() == m_selectedChangePath)
                selected = i;
        if (selected < 0 && !changes.isEmpty())
            selected = 0;
        m_selectedChange = selected;
        m_selectedChangePath = selected >= 0 ? changes[selected].toMap().value("path").toString() : QString();
        m_changes = changes;
        emit changesChanged();
        emit selectedChangeChanged();
        loadDiff();

        updateRepositoryEntry(repo, *status);
        loadBranches();
        ++m_statusEpoch;
        loadHistory();
        loadStashes();
    };

    git(repo, localTipArgs, [localTip, finish](int code, const QByteArray &out, const QByteArray &) {
        const auto parts = out.trimmed().split(' ');
        if (code == 0 && parts.size() == 2)
            *localTip = QString::fromLatin1(parts.first());
        finish();
    });
    git(repo, {"status", "--porcelain=v2", "--branch", "-z", "--untracked-files=all", "--ignore-submodules=dirty"},
        [status, statusError, finish](int code, const QByteArray &out, const QByteArray &err) {
            if (code == 0)
                *status = parseStatus(out);
            else
                *statusError = QString::fromUtf8(err).trimmed();
            finish();
        });
    git(repo, {"remote"}, [remotes, finish](int, const QByteArray &out, const QByteArray &) {
        *remotes = QString::fromUtf8(out).split('\n', Qt::SkipEmptyParts);
        finish();
    });
    git(repo, {"rev-parse", "--absolute-git-dir", "--git-common-dir", "--show-toplevel"},
        [gitDirs, finish](int, const QByteArray &out, const QByteArray &) {
            *gitDirs = QString::fromUtf8(out).split('\n', Qt::SkipEmptyParts);
            finish();
        });
}

void Backend::selectChange(int index) {
    if (index < 0 || index >= m_changes.size())
        return;
    if (m_selectedStash >= 0) {
        m_selectedStash = -1;
        m_selectedStashSha.clear();
        emit selectedStashChanged();
    }
    if (index == m_selectedChange)
        return;
    m_selectedChange = index;
    m_selectedChangePath = m_changes[index].toMap().value("path").toString();
    emit selectedChangeChanged();
    loadDiff();
}

void Backend::setIncluded(int index, bool included) {
    if (index < 0 || index >= m_changes.size())
        return;
    QVariantMap change = m_changes[index].toMap();
    if (change.value("included").toBool() == included)
        return;
    change["included"] = included;
    m_changes[index] = change;
    if (included)
        m_excluded.remove(change.value("path").toString());
    else
        m_excluded.insert(change.value("path").toString(), true);
    emit changesChanged();
}

void Backend::setAllIncluded(bool included) {
    for (int i = 0; i < m_changes.size(); ++i) {
        QVariantMap change = m_changes[i].toMap();
        change["included"] = included;
        m_changes[i] = change;
        if (included)
            m_excluded.remove(change.value("path").toString());
        else
            m_excluded.insert(change.value("path").toString(), true);
    }
    emit changesChanged();
}

// Diffs ------------------------------------------------------------------

QVariantList Backend::parseDiff(const QByteArray &output, QString *note) {
    QVariantList lines;
    note->clear();
    bool inHunk = false;
    int oldLine = 0, newLine = 0;
    // A diff stopped at maxDiffBytes ends partway through a line.
    const bool cut = output.size() >= maxDiffBytes;
    const QByteArray whole = cut ? output.left(std::max<qsizetype>(0, output.lastIndexOf('\n'))) : output;
    for (const QByteArray &raw : whole.split('\n')) {
        const QString line = QString::fromUtf8(raw);
        if (line.startsWith("Binary files ") || line == "GIT binary patch") {
            *note = "binary";
            return {};
        }
        if (line.startsWith("diff --git ")) {
            inHunk = false;
            continue;
        }
        if (line.startsWith("@@")) {
            // @@ -12,7 +12,9 @@ context
            static const QRegularExpression header("^@@+ -(\\d+)(?:,\\d+)? \\+(\\d+)(?:,\\d+)? @@+(.*)$");
            const auto match = header.match(line);
            oldLine = match.captured(1).toInt();
            newLine = match.captured(2).toInt();
            inHunk = true;
            lines << QVariantMap{{"k", "h"}, {"o", 0}, {"n", 0}, {"t", clip(line)}};
        } else if (!inHunk) {
            continue;
        } else if (line.startsWith('+')) {
            lines << QVariantMap{{"k", "+"}, {"o", 0}, {"n", newLine++}, {"t", clip(line.mid(1))}};
        } else if (line.startsWith('-')) {
            lines << QVariantMap{{"k", "-"}, {"o", oldLine++}, {"n", 0}, {"t", clip(line.mid(1))}};
        } else if (line.startsWith(' ')) {
            lines << QVariantMap{{"k", " "}, {"o", oldLine++}, {"n", newLine++}, {"t", clip(line.mid(1))}};
        } else if (line.startsWith('\\')) {
            lines << QVariantMap{{"k", "\\"}, {"o", 0}, {"n", 0}, {"t", line.mid(2)}};
        }
        if (lines.size() >= maxDiffLines) {
            *note = "large";
            break;
        }
    }
    // A no-newline marker can sit between the two halves of a replacement.
    int remainingTokens = 32000; // Bound work across all hunks in a single diff.
    const auto kind = [&](int i) { return lines.at(i).toMap().value("k").toString(); };
    for (int i = 0; i < lines.size();) {
        if (kind(i) != "-") {
            ++i;
            continue;
        }
        const int first = i;
        while (i < lines.size() && (kind(i) == "-" || kind(i) == "\\"))
            ++i;
        const int split = i;
        while (i < lines.size() && (kind(i) == "+" || kind(i) == "\\"))
            ++i;
        markChangedWords(lines, first, split, i, remainingTokens);
    }
    if (cut && note->isEmpty())
        *note = "large";
    else if (lines.isEmpty())
        *note = "empty";
    return lines;
}

void Backend::loadDiff() {
    const int generation = ++m_diffGeneration;
    if (m_selectedChange < 0) {
        m_diff.clear();
        m_diffNote.clear();
        emit diffChanged();
        return;
    }
    const QVariantMap change = m_changes[m_selectedChange].toMap();
    const QString path = change.value("path").toString();
    // Every diff shown passes --no-ext-diff and --no-textconv, so a
    // repository's config can't make showing one run a program, and a
    // submodule's own files aren't looked at: that would run git inside it,
    // under its config.
    QStringList args;
    if (change.value("untracked").toBool())
        args = {"diff", "--no-index", "--no-ext-diff", "--no-textconv", "--", "/dev/null", path};
    else if (m_unborn)
        args = {"diff", "--cached", "--no-ext-diff", "--no-textconv", "--ignore-submodules=dirty", "--", path};
    else {
        args = {"diff", "HEAD", "--no-ext-diff", "--no-textconv", "--ignore-submodules=dirty", "-M", "--", path};
        if (!change.value("oldPath").toString().isEmpty())
            args << change.value("oldPath").toString();
    }
    const QString repo = m_currentPath;
    git(repo, args, [this, generation, repo](int, const QByteArray &out, const QByteArray &) {
        if (generation != m_diffGeneration || repo != m_currentPath)
            return;
        m_diff = parseDiff(out, &m_diffNote);
        emit diffChanged();
    }, {}, maxDiffBytes);
}

// Branches ---------------------------------------------------------------

void Backend::loadBranches() {
    const int generation = ++m_branchesGeneration;
    const QString repo = m_currentPath;
    git(repo,
        {"for-each-ref", "--sort=-committerdate",
         "--format=%(refname)%1f%(refname:short)%1f%(worktreepath)%1f%(HEAD)", "refs/heads", "refs/remotes"},
        [this, generation, repo](int, const QByteArray &out, const QByteArray &) {
            if (generation != m_branchesGeneration || repo != m_currentPath)
                return;
            QVariantList local, remote;
            QSet<QString> localNames;
            QList<QStringList> remoteRefs;
            for (const QString &line : QString::fromUtf8(out).split('\n', Qt::SkipEmptyParts)) {
                const QStringList f = line.split(QChar(0x1f));
                if (f.size() < 4)
                    continue;
                if (f[0].startsWith("refs/heads/")) {
                    localNames << f[1];
                    const QString worktree = QDir::cleanPath(f[2]);
                    local << QVariantMap{{"name", f[1]},
                                         {"remote", false},
                                         {"current", f[3] == "*"},
                                         {"worktree", f[2].isEmpty() || worktree == repo ? QString() : worktree}};
                } else if (!f[0].endsWith("/HEAD")) {
                    remoteRefs << f;
                }
            }
            for (const QStringList &f : std::as_const(remoteRefs))
                if (!localNames.contains(f[1].section('/', 1)))
                    remote << QVariantMap{
                        {"name", f[1]}, {"remote", true}, {"current", false}, {"worktree", QString()}};
            m_branches = local + remote;
            emit branchesChanged();
        });
}

void Backend::switchBranch(const QString &name, bool remote) {
    // After --, a name is only ever a branch, never an option.
    if (remote)
        action("switch", {"switch", "--track", "--", name});
    else
        action("switch", {"switch", "--", name});
}

void Backend::createBranch(const QString &name) {
    const QString trimmed = name.trimmed();
    if (!trimmed.isEmpty())
        action("switch", {"switch", "-c", trimmed, "--"});
}

// History ----------------------------------------------------------------

void Backend::setHistoryQuery(const QString &query) {
    if (m_historyQuery == query.trimmed())
        return;
    m_historyQuery = query.trimmed();
    emit historyQueryChanged();
    if (!m_currentPath.isEmpty())
        loadHistory();
}

void Backend::setSearching(bool searching) {
    if (m_searching == searching)
        return;
    m_searching = searching;
    emit searchingChanged();
}

void Backend::loadHistory() {
    const int generation = ++m_historyGeneration;
    if (m_log)
        m_log->kill();
    setSearching(!m_historyQuery.isEmpty() && !m_unborn);
    const QString repo = m_currentPath;
    if (m_unborn) {
        m_commits.clear();
        m_commitsFiltered = false;
        emit commitsChanged();
        selectCommit(-1);
        return;
    }
    // Commits the remote doesn't have yet are marked in the list.
    if (m_remote.isEmpty()) {
        readHistory(generation, {});
        return;
    }
    // A search needs every unpushed commit, which can mean walking the whole
    // branch, so that list is kept until the next status rather than walked
    // again on every query.
    const bool searching = !m_historyQuery.isEmpty();
    if (searching && m_searchUnpushedEpoch == m_statusEpoch && m_searchUnpushedRepo == repo) {
        readHistory(generation, m_searchUnpushed);
        return;
    }
    QStringList unpushedArgs{"rev-list"};
    if (!searching)
        unpushedArgs << "--max-count=" + QString::number(historyLength);
    if (!m_upstream.isEmpty())
        unpushedArgs << "@{upstream}..HEAD";
    else
        unpushedArgs << "HEAD" << "--not" << "--remotes";
    const int epoch = m_statusEpoch;
    git(repo, unpushedArgs, [this, generation, repo, searching, epoch](int code, const QByteArray &unpushedOut,
                                                                       const QByteArray &) {
        if (repo != m_currentPath)
            return;
        QSet<QString> unpushed;
        for (const QString &sha : QString::fromUtf8(unpushedOut).split('\n', Qt::SkipEmptyParts))
            unpushed << sha;
        // Kept even if the query changed meanwhile: the next one reuses it.
        if (searching && code == 0 && epoch == m_statusEpoch) {
            m_searchUnpushed = unpushed;
            m_searchUnpushedRepo = repo;
            m_searchUnpushedEpoch = epoch;
        }
        if (generation == m_historyGeneration)
            readHistory(generation, unpushed);
    });
}

// Stream the branch in Git's order. The limit applies to matches, so a rare
// term can find an older commit without loading the entire log into memory.
void Backend::readHistory(int generation, const QSet<QString> &unpushed) {
    auto *log = new QProcess(this);
    m_log = log;
    log->setWorkingDirectory(m_currentPath);
    log->setProcessEnvironment(gitEnvironment());
    const QString query = m_historyQuery;
    struct Results {
        QByteArray partial;
        QVariantList commits;
    };
    auto result = std::make_shared<Results>();
    auto read = [log, result, query, unpushed] {
        auto &data = result->partial;
        data += log->readAllStandardOutput();
        int start = 0;
        while (result->commits.size() < historyLength) {
            const int end = data.indexOf('\0', start);
            if (end < 0)
                break;
            const QString record = QString::fromUtf8(data.constData() + start, end - start);
            start = end + 1;
            const auto f = record.split(QChar(0x1f));
            if (f.size() < 6)
                continue;
            if (!query.isEmpty() && !f[0].contains(query, Qt::CaseInsensitive)
                && !f[2].contains(query, Qt::CaseInsensitive) && !f[4].contains(query, Qt::CaseInsensitive)
                && !f.value(6).contains(query, Qt::CaseInsensitive))
                continue;
            result->commits << QVariantMap{{"sha", f[0]}, {"shortSha", f[1]}, {"author", f[2]},
                                           {"time", f[3].toLongLong()}, {"summary", f[4]}, {"refs", f[5]},
                                           {"unpushed", unpushed.contains(f[0])}};
        }
        data.remove(0, start);
        if (result->commits.size() == historyLength && log->state() == QProcess::Running)
            log->kill();
    };
    connect(log, &QProcess::readyReadStandardOutput, this, read);
    auto finish = [this, log, generation, result, read, query](int code, QProcess::ExitStatus status) {
        if (log == m_log)
            m_log = nullptr;
        log->deleteLater();
        if (generation != m_historyGeneration)
            return;
        read();
        setSearching(false);
        const auto &commits = result->commits;
        // Reaching the limit kills git on purpose; anything else short of it
        // that didn't exit cleanly is a failure, a crash included.
        if ((code || status != QProcess::NormalExit) && commits.size() < historyLength) {
            const QString error = QString::fromUtf8(log->readAllStandardError()).trimmed();
            fail(error.isEmpty() ? tr("Could not read the history.") : error);
        }
        // Follow a new tip, but preserve the selected SHA on a refresh.
        int selected = commits.isEmpty() ? -1 : 0;
        if (!m_commits.isEmpty() && !commits.isEmpty() &&
            m_commits.first().toMap().value("sha") == commits.first().toMap().value("sha")) {
            for (int i = 0; i < commits.size(); ++i)
                if (commits[i].toMap().value("sha").toString() == m_selectedCommitSha)
                    selected = i;
        }
        m_commits = commits;
        m_commitsFiltered = !query.isEmpty();
        emit commitsChanged();
        m_selectedCommit = -2;
        selectCommit(selected);
    };
    connect(log, &QProcess::finished, this, finish);
    connect(log, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(-1, QProcess::CrashExit);
    });
    QStringList args{"log", "-z", "--format=%H%x1f%h%x1f%an%x1f%at%x1f%s%x1f%D" +
                      (query.isEmpty() ? QString() : QString("%x1f%b"))};
    if (query.isEmpty())
        args << "-n" << QString::number(historyLength);
    log->start("git", gitArguments(args));
    log->closeWriteChannel();
}

void Backend::selectCommit(int index) {
    if (index == m_selectedCommit)
        return;
    m_selectedCommit = index >= 0 && index < m_commits.size() ? index : -1;
    m_selectedCommitSha = m_selectedCommit >= 0 ? m_commits[m_selectedCommit].toMap().value("sha").toString() : QString();
    emit selectedCommitChanged();
    loadCommit();
}

void Backend::loadCommit() {
    const int generation = ++m_commitGeneration;
    ++m_commitDiffGeneration;
    if (m_selectedCommit < 0) {
        m_commitInfo.clear();
        m_commitFiles.clear();
        m_selectedCommitFile = -1;
        m_commitDiff.clear();
        m_commitDiffNote.clear();
        emit commitInfoChanged();
        emit commitDiffChanged();
        return;
    }
    const QString repo = m_currentPath;
    const QString sha = m_selectedCommitSha;
    git(repo, {"show", "-s", "--format=%H%x1f%an%x1f%ae%x1f%at%x1f%B", sha},
        [this, generation, repo, sha](int, const QByteArray &infoOut, const QByteArray &) {
            if (generation != m_commitGeneration || repo != m_currentPath)
                return;
            const QStringList f = QString::fromUtf8(infoOut).split(QChar(0x1f));
            QVariantMap info;
            if (f.size() >= 5) {
                const QString message = f[4].trimmed();
                info = {{"sha", f[0]},
                        {"author", f[1]},
                        {"email", f[2]},
                        {"time", f[3].toLongLong()},
                        {"summary", message.section('\n', 0, 0)},
                        {"body", message.section('\n', 1).trimmed()}};
            }
            git(repo, {"show", "--format=", "--name-status", "-z", "-M", "--diff-merges=first-parent", sha},
                [this, generation, repo, info](int, const QByteArray &out, const QByteArray &) {
                    if (generation != m_commitGeneration || repo != m_currentPath)
                        return;
                    const QVariantList files = parseNameStatus(out);
                    m_commitInfo = info;
                    m_commitFiles = files;
                    emit commitInfoChanged();
                    m_selectedCommitFile = -2;
                    selectCommitFile(files.isEmpty() ? -1 : 0);
                });
        });
}

QVariantList Backend::parseNameStatus(const QByteArray &output) {
    QVariantList files;
    const QList<QByteArray> tokens = output.split('\0');
    for (int i = 0; i + 1 < tokens.size(); ++i) {
        const QString code = QString::fromUtf8(tokens[i]).trimmed();
        if (code.isEmpty())
            continue;
        if ((code[0] == 'R' || code[0] == 'C') && i + 2 < tokens.size()) {
            files << QVariantMap{{"path", QString::fromUtf8(tokens[i + 2])},
                                 {"oldPath", code[0] == 'R' ? QString::fromUtf8(tokens[i + 1]) : QString()},
                                 {"status", code[0] == 'R' ? "R" : "A"}};
            i += 2;
        } else {
            files << QVariantMap{{"path", QString::fromUtf8(tokens[i + 1])},
                                 {"oldPath", QString()},
                                 {"status", statusLetter(code[0] == 'T' ? QChar('M') : code[0], ' ')}};
            i += 1;
        }
    }
    return files;
}

void Backend::selectCommitFile(int index) {
    if (index == m_selectedCommitFile)
        return;
    m_selectedCommitFile = index >= 0 && index < m_commitFiles.size() ? index : -1;
    loadCommitDiff();
}

void Backend::loadCommitDiff() {
    const int generation = ++m_commitDiffGeneration;
    if (m_selectedCommitFile < 0) {
        m_commitDiff.clear();
        m_commitDiffNote.clear();
        emit commitDiffChanged();
        return;
    }
    const QVariantMap file = m_commitFiles[m_selectedCommitFile].toMap();
    QStringList args{"show", "--format=", "--no-ext-diff", "--no-textconv", "-M", "--diff-merges=first-parent",
                     m_selectedCommitSha, "--", file.value("path").toString()};
    if (!file.value("oldPath").toString().isEmpty())
        args << file.value("oldPath").toString();
    const QString repo = m_currentPath;
    git(repo, args, [this, generation, repo](int, const QByteArray &out, const QByteArray &) {
        if (generation != m_commitDiffGeneration || repo != m_currentPath)
            return;
        m_commitDiff = parseDiff(out, &m_commitDiffNote);
        emit commitDiffChanged();
    }, {}, maxDiffBytes);
}

// Stashes ----------------------------------------------------------------

QVariantList Backend::parseStashes(const QByteArray &output) {
    // "On main: message" for a stash given a message, "WIP on main: abc123
    // subject" for one git named after the last commit.
    static const QRegularExpression subject("^(WIP on|On) (.+?): (.*)$");
    QVariantList stashes;
    for (const QString &line : QString::fromUtf8(output).split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = line.split(QChar(0x1f));
        if (f.size() < 4)
            continue;
        const auto match = subject.match(f[2]);
        const bool named = match.hasMatch() && match.captured(1) == "On";
        stashes << QVariantMap{{"ref", f[0]},
                               {"sha", f[1]},
                               {"branch", match.hasMatch() ? match.captured(2) : QString()},
                               {"message", named ? match.captured(3) : QString()},
                               {"time", f[3].toLongLong()}};
    }
    return stashes;
}

void Backend::loadStashes() {
    const int generation = ++m_stashesGeneration;
    const QString repo = m_currentPath;
    git(repo, {"stash", "list", "--format=%gd%x1f%H%x1f%gs%x1f%ct"},
        [this, generation, repo](int, const QByteArray &out, const QByteArray &) {
            if (generation != m_stashesGeneration || repo != m_currentPath)
                return;
            // Git keeps one list for every branch and worktree; like GitHub
            // Desktop, show only the ones made on the branch that is out.
            const QString branch = m_detached ? QStringLiteral("(no branch)") : m_branch;
            m_stashes.clear();
            for (const QVariant &stash : parseStashes(out))
                if (stash.toMap().value("branch").toString() == branch)
                    m_stashes << stash;
            emit stashesChanged();
            // The stash on show stays on show while it exists.
            int selected = -1;
            for (int i = 0; i < m_stashes.size(); ++i)
                if (!m_selectedStashSha.isEmpty() && m_stashes[i].toMap().value("sha").toString() == m_selectedStashSha)
                    selected = i;
            if (selected != m_selectedStash) {
                m_selectedStash = selected;
                if (selected < 0)
                    m_selectedStashSha.clear();
                emit selectedStashChanged();
            }
        });
}

void Backend::selectStash(int index) {
    // -1 lets go of the stash, and the right side shows the changes again.
    if (index == -1) {
        if (m_selectedStash < 0)
            return;
        ++m_stashGeneration;
        ++m_stashDiffGeneration;
        m_selectedStash = -1;
        m_selectedStashSha.clear();
        emit selectedStashChanged();
        return;
    }
    if (index < 0 || index >= m_stashes.size())
        return;
    m_selectedStash = index;
    m_selectedStashSha = m_stashes[index].toMap().value("sha").toString();
    emit selectedStashChanged();
    loadStash();
}

void Backend::loadStash() {
    const int generation = ++m_stashGeneration;
    ++m_stashDiffGeneration;
    const QString repo = m_currentPath;
    const QString sha = m_selectedStashSha;
    m_stashInfo = m_stashes[m_selectedStash].toMap();
    // A stash is a commit whose first parent is where it was made; its third
    // parent, when there is one, holds the untracked files it took.
    git(repo, {"diff", "--name-status", "-z", "-M", sha + "^1", sha},
        [this, generation, repo, sha](int, const QByteArray &tracked, const QByteArray &) {
            if (generation != m_stashGeneration || repo != m_currentPath)
                return;
            git(repo, {"show", "--format=", "--name-status", "-z", sha + "^3"},
                [this, generation, repo, tracked](int code, const QByteArray &untracked, const QByteArray &) {
                    if (generation != m_stashGeneration || repo != m_currentPath)
                        return;
                    QVariantList files = parseNameStatus(tracked);
                    if (code == 0)
                        for (QVariant file : parseNameStatus(untracked)) {
                            QVariantMap map = file.toMap();
                            map["untracked"] = true;
                            files << map;
                        }
                    m_stashFiles = files;
                    emit stashInfoChanged();
                    m_selectedStashFile = -2;
                    selectStashFile(files.isEmpty() ? -1 : 0);
                });
        });
}

void Backend::selectStashFile(int index) {
    if (index == m_selectedStashFile)
        return;
    m_selectedStashFile = index >= 0 && index < m_stashFiles.size() ? index : -1;
    loadStashDiff();
}

void Backend::loadStashDiff() {
    const int generation = ++m_stashDiffGeneration;
    if (m_selectedStashFile < 0) {
        m_stashDiff.clear();
        m_stashDiffNote.clear();
        emit stashDiffChanged();
        return;
    }
    const QVariantMap file = m_stashFiles[m_selectedStashFile].toMap();
    const QString sha = m_selectedStashSha;
    QStringList args = file.value("untracked").toBool()
                           ? QStringList{"show", "--format=", "--no-ext-diff", "--no-textconv", sha + "^3", "--", file.value("path").toString()}
                           : QStringList{"diff", "--no-ext-diff", "--no-textconv", "-M", sha + "^1", sha, "--", file.value("path").toString()};
    if (!file.value("oldPath").toString().isEmpty())
        args << file.value("oldPath").toString();
    const QString repo = m_currentPath;
    git(repo, args, [this, generation, repo](int, const QByteArray &out, const QByteArray &) {
        if (generation != m_stashDiffGeneration || repo != m_currentPath)
            return;
        m_stashDiff = parseDiff(out, &m_stashDiffNote);
        emit stashDiffChanged();
    }, {}, maxDiffBytes);
}

void Backend::stashAll() {
    if (!m_changes.isEmpty())
        action("stash", {"stash", "push", "--include-untracked"});
}

void Backend::stashChange(int index) {
    if (index < 0 || index >= m_changes.size())
        return;
    const QVariantMap change = m_changes[index].toMap();
    QByteArray paths = change.value("path").toString().toUtf8() + '\0';
    if (!change.value("oldPath").toString().isEmpty())
        paths += change.value("oldPath").toString().toUtf8() + '\0';
    action("stash", {"stash", "push", "--include-untracked", "--pathspec-from-file=-", "--pathspec-file-nul"}, {},
           paths);
}

void Backend::restoreStash(int index) {
    if (index >= 0 && index < m_stashes.size())
        action("restore", {"stash", "pop", m_stashes[index].toMap().value("ref").toString()});
}

void Backend::dropStash(int index) {
    if (index >= 0 && index < m_stashes.size())
        action("drop", {"stash", "drop", m_stashes[index].toMap().value("ref").toString()});
}

// Discarding ---------------------------------------------------------------

void Backend::discardChange(int index) {
    if (index >= 0 && index < m_changes.size())
        discard({m_changes[index]});
}

void Backend::discardAll() {
    discard(m_changes);
}

void Backend::discard(const QVariantList &changes) {
    if (!m_busy.isEmpty() || m_currentPath.isEmpty() || changes.isEmpty())
        return;
    // Every file that is there now goes to the Trash first; one that can't
    // keeps its changes, and git is only asked to restore the rest.
    QByteArray tracked;
    QStringList kept;
    const QString root = QFileInfo(m_currentPath).canonicalFilePath();
    for (const QVariant &entry : changes) {
        const QVariantMap change = entry.toMap();
        const QString path = change.value("path").toString();
        if (path.isEmpty())
            continue;
        const QString file = QDir(m_currentPath).absoluteFilePath(path);
        // A broken symlink is there too, though exists() follows it.
        const QFileInfo info(file);
        // A folder on the way can be a symlink to somewhere else, and what
        // is there isn't the repository's to throw away.
        const QString folder = QFileInfo(info.absolutePath()).canonicalFilePath();
        if (root.isEmpty() || (!folder.isEmpty() && folder != root && !folder.startsWith(root + '/'))) {
            kept << path;
            continue;
        }
        if ((info.exists() || info.isSymLink()) && !m_trash(file)) {
            kept << path;
            continue;
        }
        if (change.value("untracked").toBool())
            continue;
        tracked += path.toUtf8() + '\0';
        if (!change.value("oldPath").toString().isEmpty())
            tracked += change.value("oldPath").toString().toUtf8() + '\0';
    }
    const QString keptMessage = kept.isEmpty() ? QString()
                                               : tr("These couldn't be moved to the Trash, so their changes were kept:")
                                                     + "\n" + kept.join('\n');
    if (tracked.isEmpty()) {
        refresh();
        if (!keptMessage.isEmpty())
            fail(keptMessage);
        return;
    }
    // A branch with no commits yet has nothing to go back to: the files
    // only leave the index.
    const QStringList restore = m_unborn
        ? QStringList{"rm", "--cached", "-q", "-r", "--pathspec-from-file=-", "--pathspec-file-nul"}
        : QStringList{"restore", "--source=HEAD", "--staged", "--worktree", "--pathspec-from-file=-", "--pathspec-file-nul"};
    action("discard", restore, [this, keptMessage] {
        if (!keptMessage.isEmpty())
            fail(keptMessage);
    }, tracked);
}

void Backend::copyText(const QString &text) {
    if (auto *clipboard = QGuiApplication::clipboard()) {
        clipboard->setText(text);
        emit copied();
    }
}

// Pass paths as arguments, even when a folder contains shell punctuation.
// Omarchy's launchers know the user's choice of GUI or terminal editor.
void Backend::openInTerminal(const QString &path) {
    const QString dir = QFileInfo(path).absoluteFilePath();
    if (!path.isEmpty() && QDir(dir).exists()) {
        for (const auto &name : {"omarchy-launch-terminal", "xdg-terminal-exec"}) {
            const QString exe = QStandardPaths::findExecutable(name);
            if (!exe.isEmpty() && QProcess::startDetached(exe, {"--dir=" + dir}))
                return;
        }
        QStringList command = QProcess::splitCommand(qEnvironmentVariable("TERMINAL"));
        if (command.isEmpty())
            command << "x-terminal-emulator";
        const QString program = command.takeFirst();
        if (QProcess::startDetached(program, command, dir))
            return;
    }
    fail(tr("Could not open a terminal in this folder."));
}

void Backend::openChangedFile(const QString &path) {
    const QFileInfo file(QDir(m_currentPath), path);
    const QString root = QFileInfo(m_currentPath).canonicalFilePath();
    if (root.isEmpty() || !file.isFile() || !file.canonicalFilePath().startsWith(root + '/')) {
        fail(tr("This file is missing or outside the working tree."));
        return;
    }
    openInEditor(file.absoluteFilePath());
}

void Backend::openInEditor(const QString &path) {
    const QFileInfo file(path);
    if (path.isEmpty() || (!file.isDir() && !file.isFile())) {
        fail(tr("Could not open this folder in an editor."));
        return;
    }
    // Always pass an absolute path as one argument. A filename must never
    // become an editor option or choose a program by its file association.
    const QString target = file.absoluteFilePath();
    const QString dir = file.isDir() ? target : file.absolutePath();
    const QString launcher = QStandardPaths::findExecutable("omarchy-launch-editor");
    if (!launcher.isEmpty() && QProcess::startDetached(launcher, {target}))
        return;

    const QStringList tui{"vi", "vim", "nvim", "nano", "hx", "helix", "micro", "fresh", "emacsclient-t"};
    auto launch = [&](QStringList command) {
        if (command.isEmpty())
            return false;
        if (tui.contains(QFileInfo(command.first()).fileName())) {
            const QString exec = QStandardPaths::findExecutable("xdg-terminal-exec");
            if (!exec.isEmpty()) {
                command = QStringList{exec, "--dir=" + dir, "-e"} + command;
            } else {
                QStringList terminal = QProcess::splitCommand(qEnvironmentVariable("TERMINAL"));
                if (terminal.isEmpty())
                    terminal << "x-terminal-emulator";
                command = terminal + QStringList{"-e"} + command;
            }
        }
        const QString program = command.takeFirst();
        return QProcess::startDetached(program, command << target, dir);
    };
    for (const auto *variable : {"VISUAL", "EDITOR"})
        if (launch(QProcess::splitCommand(qEnvironmentVariable(variable).trimmed())))
            return;
    // Prefer native text editors before falling back to a terminal editor.
    const QStringList editors = QStringList{"code", "codium", "zed", "kate", "gnome-text-editor",
                                            "gedit", "mousepad", "xed", "pluma", "subl"}
                                + QStringList{"nvim", "vim", "nano", "vi", "hx", "micro", "helix"};
    for (const auto &editor : editors)
        if (!QStandardPaths::findExecutable(editor).isEmpty() && launch({editor}))
            return;
    fail(file.isDir() ? tr("Could not open this folder in an editor.") : tr("Could not open this file in an editor."));
}

// Drafts live outside the repository. A branch name is data, never a path.
void Backend::loadDraft(const QString &branch) {
    if (m_saveDraft.isActive())
        saveDraft();
    m_draftPath.clear();
    m_draft.clear();
    if (!branch.isEmpty()) {
        const QByteArray key = QFileInfo(m_currentPath).absoluteFilePath().toUtf8() + '\0' + branch.toUtf8();
        m_draftPath = QFileInfo(m_settingsPath).absolutePath() + "/drafts/"
                    + QCryptographicHash::hash(key, QCryptographicHash::Sha256).toHex() + ".json";
        QFile file(m_draftPath);
        if (file.open(QIODevice::ReadOnly))
            m_draft = QJsonDocument::fromJson(file.readAll()).object().toVariantMap();
    }
    emit draftLoaded();
}

void Backend::updateDraft(const QString &summary, const QString &description) {
    if (m_draftPath.isEmpty())
        return;
    m_draft = {{"summary", summary}, {"description", description}};
    m_saveDraft.start();
}

void Backend::saveDraft() {
    m_saveDraft.stop();
    if (m_draftPath.isEmpty())
        return;
    if (m_draft.value("summary").toString().isEmpty() && m_draft.value("description").toString().isEmpty()) {
        if (QFile::exists(m_draftPath) && !QFile::remove(m_draftPath))
            fail(tr("Could not remove the commit draft."));
        return;
    }
    QDir().mkpath(QFileInfo(m_draftPath).absolutePath());
    QSaveFile file(m_draftPath);
    const auto data = QJsonDocument::fromVariant(m_draft).toJson(QJsonDocument::Compact);
    if (!file.open(QIODevice::WriteOnly) || !file.setPermissions(QFile::ReadOwner | QFile::WriteOwner)
        || file.write(data) != data.size() || !file.commit())
        fail(tr("Could not save the commit draft."));
}

// Actions ----------------------------------------------------------------

void Backend::commit(const QString &summary, const QString &description) {
    if (summary.trimmed().isEmpty() || !m_busy.isEmpty() || !m_conflicts.isEmpty() || !m_workTreeChecked)
        return;
    QByteArray paths;
    int included = 0;
    for (const QVariant &change : std::as_const(m_changes)) {
        const QVariantMap map = change.toMap();
        if (!map.value("included").toBool())
            continue;
        ++included;
        paths += map.value("path").toString().toUtf8() + '\0';
        if (!map.value("oldPath").toString().isEmpty())
            paths += map.value("oldPath").toString().toUtf8() + '\0';
    }
    if (included == 0)
        return;
    QStringList message{"-m", summary.trimmed()};
    if (!description.trimmed().isEmpty())
        message << "-m" << description.trimmed();

    // Everything ticked goes in, and only that: the paths are staged, then
    // committed on their own, so anything else the user staged stays staged.
    // They go through stdin, so thousands of them never overflow a command line.
    const QStringList pathspec{"--pathspec-from-file=-", "--pathspec-file-nul"};
    const bool everything = included == m_changes.size();
    const QString repo = m_currentPath;
    const QString draftPath = m_draftPath;
    const auto draft = m_draft;
    setBusy("commit");
    git(repo, everything ? QStringList{"add", "--all"} : QStringList{"add", "--all"} + pathspec,
        [this, repo, message, pathspec, everything, paths, draftPath, draft](int code, const QByteArray &, const QByteArray &err) {
            if (code != 0) {
                setBusy({});
                fail(QString::fromUtf8(err));
                refresh();
                return;
            }
            git(repo, everything ? QStringList{"commit"} + message : QStringList{"commit"} + message + pathspec,
                [this, draftPath, draft](int code, const QByteArray &out, const QByteArray &err) {
                    setBusy({});
                    if (code != 0)
                        fail(QString::fromUtf8(err.trimmed().isEmpty() ? out : err));
                    else {
                        if (draftPath == m_draftPath && draft == m_draft) {
                            m_draft.clear();
                            saveDraft();
                            emit draftLoaded();
                        } else if (draftPath != m_draftPath) {
                            QFile file(draftPath);
                            if (file.open(QIODevice::ReadOnly) && QJsonDocument::fromJson(file.readAll()).object().toVariantMap() == draft)
                                file.remove();
                        }
                        emit committed();
                    }
                    refresh();
                },
                everything ? QByteArray() : paths);
        },
        everything ? QByteArray() : paths);
}

// A confirmation can outlive a checkout in another window. Check the actual
// branch and index again, even if Cleartree hasn't received a refresh yet.
void Backend::verifyHead(const QString &name, std::function<void()> proceed) {
    if (!m_busy.isEmpty() || m_branch.isEmpty() || m_head.isEmpty())
        return;
    setBusy(name);
    git(m_currentPath, {"status", "--porcelain=v2", "--branch", "-z", "--untracked-files=no", "--ignore-submodules=dirty"},
        [this, repo = m_currentPath, branch = m_branch, head = m_head, upstream = m_upstream, proceed]
        (int code, const QByteArray &out, const QByteArray &) {
            const auto status = parseStatus(out);
            setBusy({});
            // Another repository is open now: its window has nothing to report.
            if (repo != m_currentPath)
                return;
            if (code != 0 || status.branch != branch || branch != m_branch
                || status.head != head || head != m_head || status.upstream != upstream || upstream != m_upstream) {
                fail(tr("The branch changed. Review it and try again."));
                refresh();
                return;
            }
            if (!status.conflicts.isEmpty()) {
                fail(tr("Resolve the file conflicts before continuing."));
                refresh();
                return;
            }
            if (operationInProgress(m_gitDir)) {
                fail(tr("Finish the Git operation first"));
                refresh();
                return;
            }
            proceed();
        });
}

void Backend::markResolved(const QString &path) {
    if (!m_busy.isEmpty() || !m_conflicts.contains(path))
        return;
    const QString repo = m_currentPath;
    clearError();
    setBusy("resolve");
    // A resolution is an explicit stage of just this unmerged path. Do not
    // stage an ordinary edit if the user resolved it outside the app.
    git(repo, {"ls-files", "--unmerged", "-z", "--", path},
        [this, repo, path, head = m_head, branch = m_branch](int code, const QByteArray &out, const QByteArray &err) {
            if (code || out.isEmpty() || repo != m_currentPath || branch != m_branch || head != m_head) {
                setBusy({});
                if (repo != m_currentPath)
                    return;
                if (code)
                    fail(QString::fromUtf8(err));
                refresh();
                return;
            }
            // Git understands the conflict marker size set in .gitattributes.
            git(repo, {"-c", "core.whitespace=-blank-at-eol,-blank-at-eof,-space-before-tab",
                       "diff", "--check", "--no-ext-diff", "--no-textconv", "--ignore-submodules=dirty", "--", path},
                [this, repo, path, head, branch](int code, const QByteArray &out, const QByteArray &err) {
                    setBusy({});
                    if (repo != m_currentPath)
                        return;
                    // A whitespace rule from .gitattributes outranks the -c above,
                    // so Git can report whitespace too. It echoes the line after
                    // a whitespace problem but not after a leftover marker, which
                    // tells the two apart in any language.
                    QStringList markers;
                    const auto lines = QString::fromUtf8(out).split('\n');
                    for (qsizetype i = 0; i < lines.size(); ++i)
                        if (!lines[i].isEmpty() && !lines[i].startsWith('+')
                            && (i + 1 >= lines.size() || !lines[i + 1].startsWith('+')))
                            markers << lines[i];
                    const bool failed = code && (!err.trimmed().isEmpty() || !markers.isEmpty());
                    if (failed || branch != m_branch || head != m_head || !m_conflicts.contains(path)) {
                        if (failed)
                            fail(tr("The resolution was not staged. Check the file and try again.") + "\n"
                                 + (err.trimmed().isEmpty() ? markers.join('\n') : QString::fromUtf8(err)));
                        refresh();
                        return;
                    }
                    action("resolve", {"add", "--", path});
                });
        });
}

void Backend::undoCommit(const QString &sha) {
    if (!m_busy.isEmpty() || sha.isEmpty() || sha != m_undoableCommit || sha != m_selectedCommitSha
        || sha != m_commitInfo.value("sha").toString())
        return;

    const QString repo = m_currentPath, branch = m_branch;
    const auto info = m_commitInfo;
    setBusy("undo");
    git(repo, localTipArgs, [this, repo, branch, sha, info](int code, const QByteArray &out, const QByteArray &) {
        const auto parts = out.trimmed().split(' ');
        if (code != 0 || parts.size() != 2 || parts.first() != sha.toLatin1()
            || repo != m_currentPath || branch != m_branch || sha != m_head) {
            setBusy({});
            if (repo != m_currentPath)
                return;
            fail(tr("The branch changed or the commit is no longer local. Nothing was undone."));
            refresh();
            return;
        }
        setBusy({});
        verifyHead("undo", [this, repo, branch, sha, info, parent = QString::fromLatin1(parts.last())] {
            // Compare and swap only the confirmed branch. Leave the index and
            // working tree intact, including edits made after the commit.
            action("undo", {"update-ref", "--no-deref", "-m", "Cleartree: undo local commit",
                            "refs/heads/" + branch, parent, sha}, [this, repo, branch, info] {
                if (repo != m_currentPath || branch != m_branch)
                    return;
                m_undoableCommit.clear();
                emit statusChanged();
                if (m_draft.value("summary").toString().isEmpty() && m_draft.value("description").toString().isEmpty()) {
                    updateDraft(info.value("summary").toString(), info.value("body").toString());
                    saveDraft();
                    emit draftLoaded();
                }
                emit commitUndone();
            });
        });
    });
}

void Backend::fetch() {
    QStringList args{"fetch", "--prune"};
    if (!m_remote.isEmpty())
        args << "--" << m_remote;
    action("fetch", args);
}

void Backend::pull() {
    action("pull", {"pull", "--no-edit"});
}

void Backend::push() {
    verifyHead("push", [this] {
        const bool publishing = m_upstream.isEmpty() && !m_remote.isEmpty();
        QStringList args{"push"};
        if (publishing)
            args << "--set-upstream" << "--" << m_remote << "HEAD";
        // The user can switch repositories while Git waits for a remote.
        action("push", args, {}, {}, [this, repo = m_currentPath, publishing, branch = m_branch, remote = m_remote](QString details) {
            emit pushFailed(repo, publishing, branch, remote, withoutCredentials(details).trimmed());
        });
    });
}

void Backend::action(const QString &name, const QStringList &args, std::function<void()> after,
                     const QByteArray &input, std::function<void(const QString &)> onError) {
    // Nothing changes a repository before its files are known to be in its folder.
    if (!m_busy.isEmpty() || m_currentPath.isEmpty() || !m_workTreeChecked)
        return;
    setBusy(name);
    git(m_currentPath, args,
        [this, repo = m_currentPath, after, onError](int code, const QByteArray &out, const QByteArray &err) {
            setBusy({});
            if (code != 0) {
                const auto message = QString::fromUtf8(err.trimmed().isEmpty() ? out : err);
                // onError knows which repository it reports on. Anything
                // else would land in whichever repository is open now.
                if (onError)
                    onError(message);
                else if (repo == m_currentPath)
                    fail(message);
            } else if (after && repo == m_currentPath) {
                after();
            }
            if (repo == m_currentPath)
                refresh();
        },
        input);
}

void Backend::git(const QString &repo, const QStringList &args, Done done, const QByteArray &input,
                  qsizetype maxOutput) {
    if (!readsFiles(args)) {
        runGit(repo, args, {}, done, input, maxOutput);
        return;
    }
    runGit(repo, filterQuery, {}, [this, repo, args, done, input, maxOutput](int code, const QByteArray &out,
                                                                           const QByteArray &err) {
        const auto off = code == 0 ? filtersOff(out) : std::nullopt;
        if (code != 0)
            done(code, {}, err);
        else if (!off)
            done(-1, {}, tr("This repository names a filter Cleartree can't switch off, so its files weren't read.").toUtf8());
        else
            runGit(repo, args, *off, done, input, maxOutput);
    });
}

void Backend::runGit(const QString &repo, const QStringList &args, const QStringList &config, Done done,
                     const QByteArray &input, qsizetype maxOutput) {
    auto *process = new QProcess(this);
    process->setWorkingDirectory(repo);
    process->setProcessEnvironment(gitEnvironment(config));
    // A push still running when the window closes finishes before the app quits.
    auto locker = std::make_shared<QEventLoopLocker>();
    connect(process, &QProcess::finished, this, [process, done, locker](int code, QProcess::ExitStatus status) {
        done(status == QProcess::NormalExit ? code : -1, process->readAllStandardOutput(),
             process->readAllStandardError());
        process->deleteLater();
    });
    connect(process, &QProcess::errorOccurred, this, [process, done, locker](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        done(-1, {}, "git could not be started. Is it installed?");
        process->deleteLater();
    });
    // Past maxOutput, git stops, and what it wrote so far is the answer.
    if (maxOutput > 0)
        connect(process, &QProcess::readyReadStandardOutput, this, [process, maxOutput] {
            if (process->bytesAvailable() >= maxOutput)
                process->kill();
        });
    process->start("git", gitArguments(args));
    if (!input.isEmpty())
        process->write(input);
    process->closeWriteChannel();
}

void Backend::setBusy(const QString &busy) {
    if (m_busy == busy)
        return;
    m_busy = busy;
    emit busyChanged();
}

void Backend::fail(const QString &message) {
    QString text = withoutCredentials(message).trimmed();
    if (text.size() > 2000)
        text = text.left(2000) + QStringLiteral("…");
    m_error = text;
    emit errorChanged();
}

void Backend::clearError() {
    if (m_error.isEmpty())
        return;
    m_error.clear();
    emit errorChanged();
}
