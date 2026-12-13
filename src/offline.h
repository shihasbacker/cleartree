#pragma once

#include <QNetworkAccessManager>
#include <QNetworkRequest>
#include <QQmlNetworkAccessManagerFactory>

// Git does all of Cleartree's networking, so the window never needs any.
// Nothing it shows can make it reach a server or read a file through it,
// then: not an <img> in a commit message, even if some text were ever shown
// as rich text. The window's own files are all in its resources.
class OfflineNetworkAccessManager : public QNetworkAccessManager {
public:
    using QNetworkAccessManager::QNetworkAccessManager;

protected:
    QNetworkReply *createRequest(Operation op, const QNetworkRequest &request, QIODevice *data) override {
        // A request with no URL fails at once, as an unknown protocol.
        const QString scheme = request.url().scheme();
        if (scheme == QLatin1String("qrc"))
            return QNetworkAccessManager::createRequest(op, request, data);
        return QNetworkAccessManager::createRequest(op, QNetworkRequest(), data);
    }
};

class OfflineNetworkFactory : public QQmlNetworkAccessManagerFactory {
public:
    QNetworkAccessManager *create(QObject *parent) override { return new OfflineNetworkAccessManager(parent); }
};
