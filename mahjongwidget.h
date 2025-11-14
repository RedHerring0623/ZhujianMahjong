#ifndef MAHJONGWIDGET_H
#define MAHJONGWIDGET_H

#include <QWidget>
#include <QSharedPointer>
#include <QLineEdit>
#include <QPushButton>
#include <QVBoxLayout>
#include <QHBoxLayout>
#include <QLabel>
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
    void onDrawTile();
    void onDiscardTile(const QString &userId, int handIndex);
    void onPeng();
    void onChi(int chiType);
    void onMingGang();
    void onAnGang(int handIndex);
    void onJiaGang(int handIndex);
    void onWin();
    void onWinByDiscard();
    void onTileDiscarded(const QString &userId, const MahjongTile &tile);
    void onMeldMade(const QString &userId, const Meld &meld);
    void onLaiziSelected(const MahjongTile &tile);

protected:
    void paintEvent(QPaintEvent *event) override;
    void mousePressEvent(QMouseEvent *event) override;

private:
    void setupUI();
    void connectGameSignals();
    void updateActionButtons();
    
    // 绘制四个玩家区域
    void drawPlayerArea(QPainter &p, int playerIndex, const QRect &area);
    void drawBottomPlayer(QPainter &p, const QRect &area, const QString &userId);
    void drawTopPlayer(QPainter &p, const QRect &area, const QString &userId);
    void drawLeftPlayer(QPainter &p, const QRect &area, const QString &userId);
    void drawRightPlayer(QPainter &p, const QRect &area, const QString &userId);
    
    // 绘制手牌（带点击检测）
    QVector<QRect> drawHand(QPainter &p, const QVector<MahjongTile> &hand, 
                            int x, int y, bool horizontal, bool faceUp);
    // 绘制出牌区
    void drawDiscardArea(QPainter &p, const QVector<MahjongTile> &discards, 
                         int x, int y, int width, int height);
    // 绘制副露
    void drawMelds(QPainter &p, const QVector<Meld> &melds, 
                   int x, int y, bool horizontal);
    
    int getPlayerAreaIndex(const QString &userId) const;

private:
    QSharedPointer<GameControl> m_room;
    MahjongTile m_laiziTile;
    bool m_hasLaizi { false };
    
    // UI组件（底部玩家的操作按钮）
    QWidget *m_actionPanel;
    QHBoxLayout *m_actionLayout;
    QPushButton *m_drawButton;
    QPushButton *m_pengButton;
    QPushButton *m_chiButton;
    QPushButton *m_mingGangButton;
    QPushButton *m_anGangButton;
    QPushButton *m_jiaGangButton;
    QPushButton *m_winButton;
    QPushButton *m_winByDiscardButton;
    
    QLabel *m_laiziLabel;
    
    // 手牌点击区域（所有玩家）
    QHash<QString, QVector<QRect>> m_handTileRects;
    
    // 存储每个玩家的出牌记录
    QHash<QString, QVector<MahjongTile>> m_playerDiscards; // 玩家牌河
};

#endif // MAHJONGWIDGET_H
