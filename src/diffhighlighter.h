#pragma once

#include <QColor>
#include <QPointer>
#include <QQuickTextDocument>
#include <QSyntaxHighlighter>
#include <QVariantList>

// Qt lays out the original plain text, including tabs and wrapped lines. Only
// the backgrounds of the changed words are added to the document's layout.
class DiffHighlighter : public QSyntaxHighlighter {
    Q_OBJECT
    Q_PROPERTY(QQuickTextDocument *target READ target WRITE setTarget)
    Q_PROPERTY(QVariantList spans MEMBER m_spans NOTIFY spansChanged)
    Q_PROPERTY(QColor tint MEMBER m_tint NOTIFY tintChanged)

public:
    DiffHighlighter() : QSyntaxHighlighter(static_cast<QObject *>(nullptr)) {
        connect(this, &DiffHighlighter::spansChanged, this, &DiffHighlighter::rehighlight);
        connect(this, &DiffHighlighter::tintChanged, this, &DiffHighlighter::rehighlight);
    }

    QQuickTextDocument *target() const { return m_target; }
    void setTarget(QQuickTextDocument *target) {
        m_target = target;
        setDocument(target ? target->textDocument() : nullptr);
    }

signals:
    void spansChanged();
    void tintChanged();

protected:
    void highlightBlock(const QString &) override {
        QTextCharFormat format;
        format.setBackground(m_tint);
        for (int i = 0; i + 1 < m_spans.size(); i += 2)
            setFormat(m_spans[i].toInt(), m_spans[i + 1].toInt(), format);
    }

private:
    QPointer<QQuickTextDocument> m_target;
    QVariantList m_spans;
    QColor m_tint;
};
