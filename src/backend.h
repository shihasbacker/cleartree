#pragma once

#include <QFutureWatcher>
#include <QHash>
#include <QObject>
#include <QPair>
#include <QSet>
#include <QTimer>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

class FilePicker;

// Everything Cleartree knows about the user's repositories, and every git
// command it runs. Git itself does the work: Cleartree runs the git the user
// already has, asynchronously, so their SSH keys, credentials, hooks and
// worktrees behave exactly as they do in a terminal.
class Backend : public QObject {
    Q_OBJECT
    // The repository list: repositories on GitHub, grouped by their owner,
    // and any the user added; each one's worktrees follow it. Each is a map
    // of path, name, group (the GitHub owner, or empty), folder, github,
    // pinned, worktree, parentPath, branch, ahead, behind, changes and known
    // (whether its status has arrived).
    Q_PROPERTY(QVariantList repositories READ repositories NOTIFY repositoriesChanged)
    // Shows every local repository too, so one can be added to the list.
    Q_PROPERTY(bool showAll READ showAll WRITE setShowAll NOTIFY repositoriesChanged)
    Q_PROPERTY(int hiddenCount READ hiddenCount NOTIFY repositoriesChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    // The folders searched for repositories; the user can add and remove them.
    Q_PROPERTY(QStringList roots READ roots NOTIFY rootsChanged)
    // A clone running in the background, and the last line git printed
    // about it ("Receiving objects:  45% (450/1000)").
    Q_PROPERTY(bool cloning READ cloning NOTIFY cloningChanged)
    Q_PROPERTY(QString cloneProgress READ cloneProgress NOTIFY cloneProgressChanged)

    // The open repository.
    Q_PROPERTY(QString currentPath READ currentPath NOTIFY currentChanged)
    Q_PROPERTY(QString currentName READ currentName NOTIFY currentChanged)
    // The main repository the open folder belongs to: itself, or for a
    // linked worktree the repository it was made from, as git reports it.
    Q_PROPERTY(QString repositoryPath READ repositoryPath NOTIFY worktreesChanged)
    // That repository and all of its worktrees, main one first, as entries
    // of the full list (whether or not the repository list shows them).
    Q_PROPERTY(QVariantList worktrees READ worktrees NOTIFY worktreesChanged)
    Q_PROPERTY(bool operationPending READ operationPending NOTIFY statusChanged)
    Q_PROPERTY(QStringList conflicts READ conflicts NOTIFY statusChanged)
    Q_PROPERTY(QString head READ head NOTIFY statusChanged)
    Q_PROPERTY(QString undoableCommit READ undoableCommit NOTIFY statusChanged)
    Q_PROPERTY(QString branch READ branch NOTIFY statusChanged)
    Q_PROPERTY(QString upstream READ upstream NOTIFY statusChanged)
    Q_PROPERTY(QString remote READ remote NOTIFY statusChanged)
    Q_PROPERTY(bool detached READ detached NOTIFY statusChanged)
    Q_PROPERTY(bool unborn READ unborn NOTIFY statusChanged)
    Q_PROPERTY(int ahead READ ahead NOTIFY statusChanged)
    Q_PROPERTY(int behind READ behind NOTIFY statusChanged)
    Q_PROPERTY(qint64 lastFetched READ lastFetched NOTIFY statusChanged)
    // Local branches first, newest first, then remote branches that have no
    // local branch of the same name: name, remote, current, worktree.
    Q_PROPERTY(QVariantList branches READ branches NOTIFY branchesChanged)

    // The Changes tab: each change is path, oldPath, status (M, A, D, R or U)
    // and included (whether the next commit takes it).
    Q_PROPERTY(QVariantList changes READ changes NOTIFY changesChanged)
    Q_PROPERTY(int includedCount READ includedCount NOTIFY changesChanged)
    Q_PROPERTY(int selectedChange READ selectedChange NOTIFY selectedChangeChanged)
    Q_PROPERTY(QVariantList diff READ diff NOTIFY diffChanged)
    Q_PROPERTY(QString diffNote READ diffNote NOTIFY diffChanged)

    // The History tab.
    Q_PROPERTY(QString historyQuery READ historyQuery WRITE setHistoryQuery NOTIFY historyQueryChanged)
    Q_PROPERTY(bool searching READ searching NOTIFY searchingChanged)
    Q_PROPERTY(QVariantList commits READ commits NOTIFY commitsChanged)
    // Whether commits holds a search's matches rather than the branch's newest.
    Q_PROPERTY(bool commitsFiltered READ commitsFiltered NOTIFY commitsChanged)
    Q_PROPERTY(int selectedCommit READ selectedCommit NOTIFY selectedCommitChanged)
    Q_PROPERTY(QVariantMap commitInfo READ commitInfo NOTIFY commitInfoChanged)
    Q_PROPERTY(QVariantList commitFiles READ commitFiles NOTIFY commitInfoChanged)
    Q_PROPERTY(int selectedCommitFile READ selectedCommitFile NOTIFY commitDiffChanged)
    Q_PROPERTY(QVariantList commitDiff READ commitDiff NOTIFY commitDiffChanged)
    Q_PROPERTY(QString commitDiffNote READ commitDiffNote NOTIFY commitDiffChanged)

    // The stashes made on the current branch, newest first: ref, sha,
    // message (empty for one git named itself), branch and time.
    Q_PROPERTY(QVariantList stashes READ stashes NOTIFY stashesChanged)
    // The stash shown on the right instead of a changed file, or -1.
    Q_PROPERTY(int selectedStash READ selectedStash NOTIFY selectedStashChanged)
    Q_PROPERTY(QVariantMap stashInfo READ stashInfo NOTIFY stashInfoChanged)
    Q_PROPERTY(QVariantList stashFiles READ stashFiles NOTIFY stashInfoChanged)
    Q_PROPERTY(int selectedStashFile READ selectedStashFile NOTIFY stashDiffChanged)
    Q_PROPERTY(QVariantList stashDiff READ stashDiff NOTIFY stashDiffChanged)
    Q_PROPERTY(QString stashDiffNote READ stashDiffNote NOTIFY stashDiffChanged)

    // What git is doing right now (fetch, pull, push, commit, switch), and
    // the last thing that went wrong, in git's own words.
    Q_PROPERTY(QString busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)

public:
    // roots are the folders searched for repositories, else the ones the user
    // chose, else none; settingsPath is where
    // the last open repository is remembered. Tests pass temp directories.
    explicit Backend(const QStringList &roots = {}, const QString &settingsPath = {}, QObject *parent = nullptr);
    ~Backend() override;

    QVariantList repositories() const { return m_repositories; }
    bool scanning() const { return m_scanning; }
    bool showAll() const { return m_showAll; }
    void setShowAll(bool showAll);
    int hiddenCount() const;
    QStringList roots() const { return m_roots; }
    QString currentPath() const { return m_currentPath; }
    QString currentName() const;
    QString repositoryPath() const { return m_repositoryPath; }
    QVariantList worktrees() const;
    bool operationPending() const { return m_operationPending; }
    QStringList conflicts() const { return m_conflicts; }
    QString head() const { return m_head; }
    QString undoableCommit() const { return m_undoableCommit; }
    QString branch() const { return m_branch; }
    QString upstream() const { return m_upstream; }
    QString remote() const { return m_remote; }
    bool detached() const { return m_detached; }
    bool unborn() const { return m_unborn; }
    int ahead() const { return m_ahead; }
    int behind() const { return m_behind; }
    qint64 lastFetched() const { return m_lastFetched; }
    QVariantList branches() const { return m_branches; }
    QVariantList changes() const { return m_changes; }
    int includedCount() const;
    int selectedChange() const { return m_selectedChange; }
    QVariantList diff() const { return m_diff; }
    QString diffNote() const { return m_diffNote; }
    QString historyQuery() const { return m_historyQuery; }
    void setHistoryQuery(const QString &query);
    bool searching() const { return m_searching; }
    QVariantList commits() const { return m_commits; }
    bool commitsFiltered() const { return m_commitsFiltered; }
    int selectedCommit() const { return m_selectedCommit; }
    QVariantMap commitInfo() const { return m_commitInfo; }
    QVariantList commitFiles() const { return m_commitFiles; }
    int selectedCommitFile() const { return m_selectedCommitFile; }
    QVariantList commitDiff() const { return m_commitDiff; }
    QString commitDiffNote() const { return m_commitDiffNote; }
    QVariantList stashes() const { return m_stashes; }
    int selectedStash() const { return m_selectedStash; }
    QVariantMap stashInfo() const { return m_stashInfo; }
    QVariantList stashFiles() const { return m_stashFiles; }
    int selectedStashFile() const { return m_selectedStashFile; }
    QVariantList stashDiff() const { return m_stashDiff; }
    QString stashDiffNote() const { return m_stashDiffNote; }
    QString busy() const { return m_busy; }
    QString error() const { return m_error; }
    bool cloning() const { return m_clone != nullptr; }
    QString cloneProgress() const { return m_cloneProgress; }

    Q_INVOKABLE void rescan();
    // Adds a folder to search (a path, ~/path or file:// URL), or stops
    // searching one; either looks for repositories again. addRoot returns
    // false for a folder that doesn't exist or is already searched.
    Q_INVOKABLE bool addRoot(const QString &path);
    Q_INVOKABLE void removeRoot(const QString &path);
    // Asks for a folder with the desktop's chooser and adds it; a folder that
    // can't be added, or a chooser that fails, says why in folderPickFailed.
    Q_INVOKABLE void browseFolder();
    // Cloning: a URL goes into a new folder named after the repository,
    // inside location (a path, ~/path or file:// URL), which is made if it
    // isn't there. clonePlan says what a clone would do, for the window to
    // show before it starts: target (the folder it makes), addsFolder
    // (whether location becomes a folder Cleartree searches, because none it
    // searches holds it yet) and problem (why it can't start, or empty).
    Q_INVOKABLE QVariantMap clonePlan(const QString &url, const QString &location, const QString &name) const;
    // Clones, then searches its location if needed and opens the new
    // repository; cloned or cloneFailed says how it went.
    Q_INVOKABLE void cloneRepository(const QString &url, const QString &location, const QString &name);
    // Stops a running clone; git removes the half-made folder itself.
    Q_INVOKABLE void cancelClone();
    // Where a clone goes unless the user says otherwise: the first folder
    // searched, else ~/Code.
    Q_INVOKABLE QString defaultCloneLocation() const;
    // Asks for the clone's location with the desktop's chooser, which can
    // also make a new folder; the answer arrives in cloneLocationPicked.
    Q_INVOKABLE void browseCloneLocation();
    // The folder name git would give a clone of url: "repo" for
    // git@github.com:owner/repo.git; empty when there is none.
    Q_INVOKABLE static QString repositoryName(const QString &url);
    // Pins a GitHub repository within its owner group or keeps a local one listed.
    Q_INVOKABLE void setPinned(const QString &path, bool pinned);
    Q_INVOKABLE void openRepository(const QString &path);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void selectChange(int index);
    Q_INVOKABLE void setIncluded(int index, bool included);
    Q_INVOKABLE void setAllIncluded(bool included);
    Q_INVOKABLE void commit(const QString &summary, const QString &description);
    Q_INVOKABLE void markResolved(const QString &path);
    Q_INVOKABLE void undoCommit(const QString &sha);
    Q_INVOKABLE void selectCommit(int index);
    Q_INVOKABLE void selectCommitFile(int index);
    Q_INVOKABLE void switchBranch(const QString &name, bool remote);
    Q_INVOKABLE void createBranch(const QString &name);
    Q_INVOKABLE void fetch();
    Q_INVOKABLE void pull();
    Q_INVOKABLE void push();
    Q_INVOKABLE void clearError();

    // Stashing puts changes aside, untracked files included; restoring
    // brings a stash back and removes it.
    Q_INVOKABLE void stashAll();
    Q_INVOKABLE void stashChange(int index);
    Q_INVOKABLE void selectStash(int index);
    Q_INVOKABLE void selectStashFile(int index);
    Q_INVOKABLE void restoreStash(int index);
    Q_INVOKABLE void dropStash(int index);
    // Discarding moves each file's current content to the Trash before git
    // puts back the committed version, so nothing is lost for good.
    Q_INVOKABLE void discardChange(int index);
    Q_INVOKABLE void discardAll();
    Q_INVOKABLE void copyText(const QString &text);
    Q_INVOKABLE void openChangedFile(const QString &path);
    Q_INVOKABLE void openInEditor(const QString &path);
    Q_INVOKABLE void openInTerminal(const QString &path);
    Q_INVOKABLE QVariantMap draft() const { return m_draft; }
    Q_INVOKABLE void updateDraft(const QString &summary, const QString &description);

    // How discarded files reach the Trash; tests use a folder of their own.
    using Trash = std::function<bool(const QString &path)>;
    void setTrash(Trash trash) { m_trash = std::move(trash); }
    // The folder chooser; tests give a fake one. The backend takes it over.
    void setFilePicker(FilePicker *picker);

    // Parsers, public so the tests can feed them git's output directly.
    struct Status {
        QString head, branch, upstream;
        QStringList conflicts;
        bool detached = false, unborn = false;
        int ahead = 0, behind = 0;
        QVariantList changes;
    };
    static Status parseStatus(const QByteArray &porcelainV2);
    static QVariantList parseDiff(const QByteArray &output, QString *note);
    static QVariantList scanRoots(const QStringList &roots);
    // The GitHub owner of a repository's remote, preferring origin, from
    // `git config --get-regexp remote` output; empty when none is on GitHub.
    static QString githubOwner(const QByteArray &remoteConfig);
    // Git's words without the password or token a URL in them can carry:
    // https://user:token@host is shown as https://host.
    static QString withoutCredentials(QString text);
    // `git diff --name-status -z` output as path, oldPath and status maps.
    static QVariantList parseNameStatus(const QByteArray &output);
    // `git stash list --format=%gd%x1f%H%x1f%gs%x1f%ct` output.
    static QVariantList parseStashes(const QByteArray &output);

signals:
    void repositoriesChanged();
    void rootsChanged();
    void folderPickFailed(const QString &message);
    void cloningChanged();
    void cloneProgressChanged();
    void cloned(const QString &path);
    void cloneFailed(const QString &message);
    void cloneLocationPicked(const QString &path);
    void scanningChanged();
    void currentChanged();
    void worktreesChanged();
    void statusChanged();
    void branchesChanged();
    void changesChanged();
    void selectedChangeChanged();
    void diffChanged();
    void historyQueryChanged();
    void searchingChanged();
    void copied();
    void draftLoaded();
    void commitsChanged();
    void selectedCommitChanged();
    void commitInfoChanged();
    void commitDiffChanged();
    void busyChanged();
    void errorChanged();
    void pushFailed(const QString &repo, bool publishing, const QString &branch, const QString &remote, const QString &details);
    // A commit went in.
    void committed();
    void commitUndone();
    void stashesChanged();
    void selectedStashChanged();
    void stashInfoChanged();
    void stashDiffChanged();

private:
    using Done = std::function<void(int exitCode, const QByteArray &out, const QByteArray &err)>;
    // Runs git in a repository. A status or diff first asks which filter
    // drivers the repository defines, to switch them off. Past maxOutput
    // bytes, git is stopped and what it wrote so far is the answer.
    void git(const QString &repo, const QStringList &args, Done done, const QByteArray &input = {},
             qsizetype maxOutput = 0);
    void runGit(const QString &repo, const QStringList &args, const QStringList &config, Done done,
                const QByteArray &input = {}, qsizetype maxOutput = 0);
    // Runs a command that changes the repository, one at a time, reports its
    // failure in the window, and refreshes everything afterwards.
    void action(const QString &name, const QStringList &args, std::function<void()> after = {},
                const QByteArray &input = {}, std::function<void(const QString &)> onError = {});
    void fail(const QString &message);
    void setBusy(const QString &busy);
    void loadStatus();
    void forgetStatus();
    void verifyHead(const QString &name, std::function<void()> proceed);
    void loadBranches();
    void loadHistory();
    void setSearching(bool searching);
    void readHistory(int generation, const QSet<QString> &unpushed);
    void loadDraft(const QString &branch);
    void saveDraft();
    void loadDiff();
    void loadCommit();
    void loadCommitDiff();
    void refreshRepositoryStatuses();
    void updateRepositoryEntry(const QString &path, const Status &status);
    void saveSettings() const;
    void loadStashes();
    void loadStash();
    void loadStashDiff();
    void discard(const QVariantList &changes);
    void publishRepositories();
    // A path as the user may type it (~/path, file:// URL), absolute and clean.
    static QString expandPath(const QString &path);
    bool searched(const QString &path) const;

    QStringList m_roots;
    QString m_settingsPath;
    QString m_requestedPath;
    QVariantList m_allRepositories;
    QVariantList m_repositories;
    QStringList m_pinned;
    bool m_showAll = false;
    bool m_scanning = false;
    // The folders changed while a scan ran, so scan again when it is done.
    bool m_rescanAgain = false;
    // Whether the user chose the folders, so they are saved.
    bool m_rootsChosen = false;
    FilePicker *m_filePicker = nullptr;
    // The chooser was opened for a clone's location, not a folder to search.
    bool m_pickingCloneLocation = false;
    class QProcess *m_clone = nullptr;
    bool m_cloneCancelled = false;
    QString m_cloneProgress;
    QFutureWatcher<QVariantList> m_scan;
    QFutureWatcher<QPair<QString, Status>> m_statuses;
    QTimer m_publishRepositories;

    QString m_currentPath;
    QString m_repositoryPath;
    bool m_operationPending = false;
    // The open repository's files are in its own folder: false until its
    // first status says so, and then actions may change them.
    bool m_workTreeChecked = false;
    QStringList m_conflicts;
    QString m_branch, m_upstream, m_remote, m_head, m_undoableCommit, m_gitDir;
    bool m_detached = false, m_unborn = false;
    int m_ahead = 0, m_behind = 0;
    qint64 m_lastFetched = 0;
    QVariantList m_branches;
    QVariantList m_changes;
    QHash<QString, bool> m_excluded;
    int m_selectedChange = -1;
    QString m_selectedChangePath;
    QVariantList m_diff;
    QString m_diffNote;
    QString m_historyQuery;
    bool m_searching = false;
    QProcess *m_log = nullptr;
    QString m_draftPath;
    QVariantMap m_draft;
    QTimer m_saveDraft;
    QVariantList m_commits;
    bool m_commitsFiltered = false;
    int m_selectedCommit = -1;
    QString m_selectedCommitSha;
    QVariantMap m_commitInfo;
    QVariantList m_commitFiles;
    int m_selectedCommitFile = -1;
    QVariantList m_commitDiff;
    QString m_commitDiffNote;
    QVariantList m_stashes;
    int m_selectedStash = -1;
    QString m_selectedStashSha;
    QVariantMap m_stashInfo;
    QVariantList m_stashFiles;
    int m_selectedStashFile = -1;
    QVariantList m_stashDiff;
    QString m_stashDiffNote;
    Trash m_trash;
    QString m_busy;
    QString m_error;
    // Each load bumps its counter, and an answer for an older one is dropped,
    // so a slow reply never overwrites a newer one.
    int m_statusGeneration = 0, m_diffGeneration = 0, m_historyGeneration = 0, m_commitGeneration = 0,
        m_commitDiffGeneration = 0, m_branchesGeneration = 0, m_stashesGeneration = 0, m_stashGeneration = 0,
        m_stashDiffGeneration = 0;
    // Every unpushed commit, for searches until the next status: walking a
    // branch with no fetched remote can take a while on a large repository.
    int m_statusEpoch = 0, m_searchUnpushedEpoch = -1;
    QString m_searchUnpushedRepo;
    QSet<QString> m_searchUnpushed;
};
