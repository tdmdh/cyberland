// Stand-in for the `Quickshell` QML module: only the slice that common/Theme,
// common/Sys, common/Prefs and the apps use, so common/ loads unchanged in a
// plain Qt app. selftest.sh fails if anything starts reaching for more.
#pragma once
#include <QObject>
#include <QProcess>
#include <QQmlListProperty>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

// `Singleton { ... }`: a plain object that holds its children.
class Singleton : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QQmlListProperty<QObject> data READ data)
    Q_CLASSINFO("DefaultProperty", "data")
public:
    QQmlListProperty<QObject> data() { return {this, &m_data}; }
private:
    QList<QObject *> m_data;
};

// The app's own directory (quickshell/<app>), set by main() before any QML loads.
inline QString &qsShellDir() { static QString dir; return dir; }

class QsGlobal : public QObject {
    Q_OBJECT
    QML_NAMED_ELEMENT(Quickshell)
    QML_SINGLETON
    // Theme and Prefs find their files at shellDir + "/../<file>".
    Q_PROPERTY(QString shellDir READ shellDir CONSTANT)
public:
    QString shellDir() const { return qsShellDir(); }

    Q_INVOKABLE QVariant env(const QString &name) const {
        const QByteArray key = name.toUtf8();
        return qEnvironmentVariableIsSet(key) ? QVariant(qEnvironmentVariable(key)) : QVariant();
    }
    Q_INVOKABLE void execDetached(const QStringList &cmd) const {
        if (!cmd.isEmpty()) QProcess::startDetached(cmd.first(), cmd.mid(1));
    }
};
