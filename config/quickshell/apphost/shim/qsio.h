// Stand-in for `Quickshell.Io`: FileView, Process, SplitParser and
// StdioCollector, with the same names, properties and signals, so app QML
// reads like a module's.
#pragma once
#include <QFile>
#include <QFileSystemWatcher>
#include <QObject>
#include <QProcess>
#include <QQmlParserStatus>
#include <QSaveFile>
#include <QtQml/qqmlregistration.h>

class FileView : public QObject, public QQmlParserStatus {
    Q_OBJECT
    QML_ELEMENT
    Q_INTERFACES(QQmlParserStatus)
    Q_PROPERTY(QString path MEMBER m_path NOTIFY pathChanged)
    Q_PROPERTY(bool watchChanges MEMBER m_watchChanges NOTIFY watchChangesChanged)
    // Quickshell's, accepted so shared QML can ask for it. Loads here are
    // always synchronous (componentComplete reads the file), so it changes nothing.
    Q_PROPERTY(bool blockLoading MEMBER m_blockLoading NOTIFY blockLoadingChanged)
public:
    FileView() {
        connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] {
            watch();   // an atomic replace (rename over) drops the old watch
            emit fileChanged();
        });
        connect(this, &FileView::pathChanged, this, [this] { if (m_complete) start(); });
        connect(this, &FileView::watchChangesChanged, this, [this] { if (m_complete) watch(); });
    }
    void classBegin() override {}
    void componentComplete() override { m_complete = true; start(); }

    Q_INVOKABLE QString text() const { return m_text; }
    Q_INVOKABLE void reload() {
        QFile f(m_path);
        if (!f.open(QIODevice::ReadOnly)) { emit loadFailed(); return; }
        m_text = QString::fromUtf8(f.readAll());
        emit loaded();
    }
    // Atomic, like Quickshell's default: a reader never sees half a file.
    Q_INVOKABLE void setText(const QString &text) {
        QSaveFile f(m_path);
        if (f.open(QIODevice::WriteOnly) && f.write(text.toUtf8()) >= 0 && f.commit()) {
            m_text = text;
            watch();
            emit saved();
        } else {
            emit saveFailed();
        }
    }

signals:
    void pathChanged();
    void watchChangesChanged();
    void blockLoadingChanged();
    void loaded();
    void loadFailed();
    void fileChanged();
    void saved();
    void saveFailed();

private:
    void start() {
        if (!m_watcher.files().isEmpty()) m_watcher.removePaths(m_watcher.files());
        reload();
        watch();
    }
    void watch() {
        if (m_watchChanges && QFile::exists(m_path) && !m_watcher.files().contains(m_path))
            m_watcher.addPath(m_path);
    }

    QString m_path, m_text;
    bool m_watchChanges = false, m_complete = false, m_blockLoading = false;
    QFileSystemWatcher m_watcher;
};

// What a Process hands its output to. Quickshell's base is DataStreamParser;
// SplitParser and StdioCollector are the two kinds there are.
class DataStreamParser : public QObject {
    Q_OBJECT
    QML_ANONYMOUS
public:
    virtual void feed(const QByteArray &data) = 0;
    virtual void flush() = 0;
};

class SplitParser : public DataStreamParser {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString splitMarker MEMBER m_marker NOTIFY splitMarkerChanged)
public:
    // Bytes, not text, are buffered: a UTF-8 character can straddle two reads.
    void feed(const QByteArray &data) override {
        m_buf += data;
        const QByteArray mark = m_marker.toUtf8();
        qsizetype i;
        while (!mark.isEmpty() && (i = m_buf.indexOf(mark)) >= 0) {
            emit read(QString::fromUtf8(m_buf.left(i)));
            m_buf.remove(0, i + mark.size());
        }
    }
    void flush() override {
        if (!m_buf.isEmpty()) emit read(QString::fromUtf8(m_buf));
        m_buf.clear();
    }
signals:
    void splitMarkerChanged();
    void read(const QString &data);
private:
    QString m_marker = QStringLiteral("\n");
    QByteArray m_buf;
};

// The whole output, once the process has finished writing it.
class StdioCollector : public DataStreamParser {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString text READ text NOTIFY streamFinished)
public:
    QString text() const { return m_text; }
    void feed(const QByteArray &data) override { m_buf += data; }
    void flush() override {
        m_text = QString::fromUtf8(m_buf);
        m_buf.clear();
        emit streamFinished();
    }
signals:
    void streamFinished();
private:
    QByteArray m_buf;
    QString m_text;
};

class Process : public QObject, public QQmlParserStatus {
    Q_OBJECT
    QML_ELEMENT
    Q_INTERFACES(QQmlParserStatus)
    Q_PROPERTY(QStringList command MEMBER m_command NOTIFY commandChanged)
    Q_PROPERTY(bool running READ running WRITE setRunning NOTIFY runningChanged)
    Q_PROPERTY(DataStreamParser *stdout MEMBER m_stdout NOTIFY stdoutChanged)
    // Off closes the process's stdin: how a reader like gpg sees end of input.
    Q_PROPERTY(bool stdinEnabled READ stdinEnabled WRITE setStdinEnabled NOTIFY stdinEnabledChanged)
public:
    Process() {
        m_proc.setProcessChannelMode(QProcess::ForwardedErrorChannel);
        connect(&m_proc, &QProcess::stateChanged, this, &Process::runningChanged);
        connect(&m_proc, &QProcess::started, this, [this] {
            if (!m_stdinEnabled) m_proc.closeWriteChannel();
            emit started();
        });
        connect(&m_proc, &QProcess::readyReadStandardOutput, this, [this] {
            const QByteArray out = m_proc.readAllStandardOutput();
            if (m_stdout) m_stdout->feed(out);
        });
        connect(&m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart) m_want = false;
        });
        connect(&m_proc, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
            if (m_stdout) m_stdout->flush();
            m_want = false;
            emit exited(code, status);
        });
    }
    ~Process() override { m_proc.kill(); m_proc.waitForFinished(500); }
    void classBegin() override {}
    void componentComplete() override { m_complete = true; apply(); }

    bool running() const { return m_proc.state() != QProcess::NotRunning; }
    void setRunning(bool r) { m_want = r; if (m_complete) apply(); }

    bool stdinEnabled() const { return m_stdinEnabled; }
    void setStdinEnabled(bool on) {
        if (on == m_stdinEnabled) return;
        m_stdinEnabled = on;
        if (!on && running()) m_proc.closeWriteChannel();
        emit stdinEnabledChanged();
    }
    Q_INVOKABLE void write(const QString &data) {
        if (m_stdinEnabled && running()) m_proc.write(data.toUtf8());
    }

signals:
    void commandChanged();
    void runningChanged();
    void stdoutChanged();
    void stdinEnabledChanged();
    void started();
    void exited(int exitCode, int exitStatus);

private:
    void apply() {
        if (m_want && !running() && !m_command.isEmpty())
            m_proc.start(m_command.first(), m_command.mid(1));
        else if (!m_want && running())
            m_proc.kill();
    }

    QStringList m_command;
    DataStreamParser *m_stdout = nullptr;
    bool m_want = false, m_complete = false, m_stdinEnabled = false;
    QProcess m_proc;
};
