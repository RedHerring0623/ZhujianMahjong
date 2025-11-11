#ifndef MAHJONGWIDGET_H
#define MAHJONGWIDGET_H

#include <QWidget>
#include <QSharedPointer>
#include <QLineEdit>
#include <QPushButton>
#include <QVBoxLayout>
#include <QHBoxLayout>
#include "gamemanager.h"
#include "mahjongtile.h"

class MahjongWidget : public QWidget {
    Q_OBJECT
public:
    explicit MahjongWidget(QWidget *parent = nullptr);
    ~MahjongWidget() override;

public slots:
    void createDemoRoom();
    void startDemoGame();
    void discardByInput();
    void drawByButton();
    void onTileDiscarded(const QString &userId, const MahjongTile &tile);

protected:
    void paintEvent(QPaintEvent *event) override;

private:
    void setupControls();
    void connectGameSignals();

private:
    QSharedPointer<GameControl> m_room;
    QLineEdit *m_input;
    QPushButton *m_discardButton;
    QPushButton *m_drawButton;
    QVBoxLayout *m_mainLayout;
    QVector<QString> m_discardLog;
};

#endif // MAHJONGWIDGET_H
