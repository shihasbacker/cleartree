#pragma once

#include <QObject>
#include <QUrl>

// Asks the user for a folder. The desktop's own chooser does it in the app;
// tests give the backend a fake.
class FilePicker : public QObject {
    Q_OBJECT

public:
    explicit FilePicker(QObject *parent = nullptr) : QObject(parent) {}
    virtual ~FilePicker() = default;

    virtual void pickFolder(const QString &title) = 0;

signals:
    void folderSelected(const QUrl &url);
    void failed(const QString &message);
};
