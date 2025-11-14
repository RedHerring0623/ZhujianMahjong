#include "mahjongwidget.h"
#include "gamemanager.h"
#include "mahjonggame.h"

#include <QPainter>
#include <QMouseEvent>
#include <QMessageBox>

MahjongWidget::MahjongWidget(QWidget *parent)
    : QWidget(parent) {
    setupUI();
    setMinimumSize(1200, 800);
}

MahjongWidget::~MahjongWidget() {}

void MahjongWidget::createDemoRoom() {
    auto &mgr = GameManager::instance();
    m_room = mgr.createRoom(QStringLiteral("room-1"));
    // 添加四个演示用户ID，U1=底部(玩家), U2=右侧, U3=顶部, U4=左侧
    m_room->join(QStringLiteral("U1"));
    m_room->join(QStringLiteral("U2"));
    m_room->join(QStringLiteral("U3"));
    m_room->join(QStringLiteral("U4"));
    m_playerDiscards.clear();
    update();
}

void MahjongWidget::startDemoGame() {
    if (!m_room) return;
    if (m_room->startGame()) {
        m_playerDiscards.clear();
        connectGameSignals();
        updateActionButtons();
        update();
    }
}

void MahjongWidget::setupUI() {
    setStyleSheet("QWidget { background-color: #0a5f0a; }");
    
    // 主布局
    auto *mainLayout = new QVBoxLayout(this);
    mainLayout->setContentsMargins(0, 0, 0, 0);
    mainLayout->setSpacing(0);
    
    // 顶部癞子显示区
    m_laiziLabel = new QLabel(this);
    m_laiziLabel->setAlignment(Qt::AlignCenter);
    m_laiziLabel->setMinimumHeight(40);
    m_laiziLabel->setMaximumHeight(40);
    m_laiziLabel->setStyleSheet("QLabel { background-color: #333; color: yellow; font-size: 16pt; font-weight: bold; }");
    mainLayout->addWidget(m_laiziLabel);
    
    // 中间游戏区域（通过paintEvent绘制）
    mainLayout->addStretch(1);
    
    // 底部操作面板
    m_actionPanel = new QWidget(this);
    m_actionPanel->setMaximumHeight(60);
    m_actionLayout = new QHBoxLayout(m_actionPanel);
    m_actionLayout->setContentsMargins(10, 5, 10, 5);
    
    m_drawButton = new QPushButton(QString::fromUtf8("\xe6\x91\xb8\xe7\x89\x8c"), m_actionPanel);
    m_pengButton = new QPushButton(QString::fromUtf8("\xe7\xa2\xb0"), m_actionPanel);
    m_chiButton = new QPushButton(QString::fromUtf8("\xe5\x90\x83"), m_actionPanel);
    m_mingGangButton = new QPushButton(QString::fromUtf8("\xe6\x98\x8e\xe6\x9d\xa0"), m_actionPanel);
    m_anGangButton = new QPushButton(QString::fromUtf8("\xe6\x9a\x97\xe6\x9d\xa0"), m_actionPanel);
    m_jiaGangButton = new QPushButton(QString::fromUtf8("\xe5\x8a\xa0\xe6\x9d\xa0"), m_actionPanel);
    m_winButton = new QPushButton(QString::fromUtf8("\xe8\x87\xaa\xe6\x91\xb8"), m_actionPanel);
    m_winByDiscardButton = new QPushButton(QString::fromUtf8("\xe8\x83\xa1\xe7\x89\x8c"), m_actionPanel);
    
    // 设置按钮样式
    QString btnStyle = "QPushButton { background-color: #4a7c4a; color: white; font-size: 12pt; "
                       "border: 2px solid #2a5c2a; border-radius: 5px; padding: 8px; } "
                       "QPushButton:hover { background-color: #5a8c5a; } "
                       "QPushButton:disabled { background-color: #333; color: #666; }";
    m_drawButton->setStyleSheet(btnStyle);
    m_pengButton->setStyleSheet(btnStyle);
    m_chiButton->setStyleSheet(btnStyle);
    m_mingGangButton->setStyleSheet(btnStyle);
    m_anGangButton->setStyleSheet(btnStyle);
    m_jiaGangButton->setStyleSheet(btnStyle);
    m_winButton->setStyleSheet(btnStyle);
    m_winByDiscardButton->setStyleSheet(btnStyle);
    
    m_actionLayout->addWidget(m_drawButton);
    m_actionLayout->addWidget(m_pengButton);
    m_actionLayout->addWidget(m_chiButton);
    m_actionLayout->addWidget(m_mingGangButton);
    m_actionLayout->addWidget(m_anGangButton);
    m_actionLayout->addWidget(m_jiaGangButton);
    m_actionLayout->addWidget(m_winButton);
    m_actionLayout->addWidget(m_winByDiscardButton);
    m_actionLayout->addStretch();
    
    mainLayout->addWidget(m_actionPanel);
    
    // 连接按钮信号
    connect(m_drawButton, &QPushButton::clicked, this, &MahjongWidget::onDrawTile);
    connect(m_pengButton, &QPushButton::clicked, this, &MahjongWidget::onPeng);
    connect(m_chiButton, &QPushButton::clicked, this, [this]() { onChi(1); }); // 默认中位吃
    connect(m_mingGangButton, &QPushButton::clicked, this, &MahjongWidget::onMingGang);
    connect(m_winButton, &QPushButton::clicked, this, &MahjongWidget::onWin);
    connect(m_winByDiscardButton, &QPushButton::clicked, this, &MahjongWidget::onWinByDiscard);
    
    // 初始隐藏所有操作按钮
    updateActionButtons();
}

void MahjongWidget::onDrawTile() {
    if (!m_room || !m_room->mahjong()) return;
    if (m_room->drawTile()) {
        updateActionButtons();
        update();
    }
}

void MahjongWidget::onDiscardTile(const QString &userId, int handIndex) {
    if (!m_room || !m_room->mahjong()) return;
    auto game = m_room->mahjong();

    if (game->currentPlayerId() != userId) {
        return;
    }

    if (m_room->discardTile(handIndex)) {
        updateActionButtons();
        update();
    }
}

void MahjongWidget::onPeng() {
    if (!m_room || !m_room->mahjong()) return;
    auto game = m_room->mahjong();
    const QString currentUser = game->currentPlayerId();
    if (game->doPeng(currentUser)) {
        const QString source = game->lastDiscardPlayer();
        if (!source.isEmpty()) {
            m_playerDiscards[source] = game->riverOf(source);
        }
        m_playerDiscards[currentUser] = game->riverOf(currentUser);
        updateActionButtons();
        update();
    }
}

void MahjongWidget::onChi(int chiType) {
    if (!m_room || !m_room->mahjong()) return;
    auto game = m_room->mahjong();
    const QString currentUser = game->currentPlayerId();
    if (game->doChi(currentUser, chiType)) {
        const QString source = game->lastDiscardPlayer();
        if (!source.isEmpty()) {
            m_playerDiscards[source] = game->riverOf(source);
        }
        m_playerDiscards[currentUser] = game->riverOf(currentUser);
        updateActionButtons();
        update();
    }
}

void MahjongWidget::onMingGang() {
    if (!m_room || !m_room->mahjong()) return;
    auto game = m_room->mahjong();
    const QString currentUser = game->currentPlayerId();
    if (game->doMingGang(currentUser)) {
        m_playerDiscards[currentUser] = game->riverOf(currentUser);
        updateActionButtons();
        update();
    }
}

void MahjongWidget::onAnGang(int handIndex) {
    if (!m_room || !m_room->mahjong()) return;
    auto game = m_room->mahjong();
    const QString currentUser = game->currentPlayerId();
    if (game->doAnGang(currentUser, handIndex)) {
        m_playerDiscards[currentUser] = game->riverOf(currentUser);
        updateActionButtons();
        update();
    }
}

void MahjongWidget::onJiaGang(int handIndex) {
    if (!m_room || !m_room->mahjong()) return;
    auto game = m_room->mahjong();
    const QString currentUser = game->currentPlayerId();
    if (game->doJiaGang(currentUser, handIndex)) {
        m_playerDiscards[currentUser] = game->riverOf(currentUser);
        updateActionButtons();
        update();
    }
}

void MahjongWidget::onWin() {
    if (!m_room || !m_room->mahjong()) return;
    auto game = m_room->mahjong();
    const QString currentUser = game->currentPlayerId();
    if (game->doWin(currentUser)) {
        QMessageBox::information(this, QStringLiteral("胜利"),
                                QStringLiteral("恭喜，自摸胡！"));
        updateActionButtons();
        update();
    }
}

void MahjongWidget::onWinByDiscard() {
    if (!m_room || !m_room->mahjong()) return;
    auto game = m_room->mahjong();
    const QString currentUser = game->currentPlayerId();
    if (game->doWinByDiscard(currentUser)) {
        QMessageBox::information(this, QStringLiteral("胜利"),
                                QStringLiteral("恭喜，胡牌成功！"));
        updateActionButtons();
        update();
    }
}

void MahjongWidget::connectGameSignals() {
    auto game = m_room->mahjong();
    if (!game) return;
    connect(game.get(), &MahjongGame::tileDiscarded, this, &MahjongWidget::onTileDiscarded);
    connect(game.get(), &MahjongGame::meldMade, this, &MahjongWidget::onMeldMade);
    connect(game.get(), &MahjongGame::laiziSelected, this, &MahjongWidget::onLaiziSelected);
}

void MahjongWidget::onTileDiscarded(const QString &userId, const MahjongTile &tile) {
    m_playerDiscards[userId].push_back(tile);
    updateActionButtons();
    update();
}

void MahjongWidget::onMeldMade(const QString &userId, const Meld &meld) {
    Q_UNUSED(userId);
    if (m_room) {
        auto game = m_room->mahjong();
        if (game) {
            m_playerDiscards[userId] = game->riverOf(userId);
        }
    }
    updateActionButtons();
    update();
}

void MahjongWidget::onLaiziSelected(const MahjongTile &tile) {
    m_laiziTile = tile;
    m_hasLaizi = true;
    m_laiziLabel->setText(QString::fromUtf8("\xe3\x80\x90 \xe7\x99\x9e\xe5\xad\x90\xe7\x89\x8c: %1 \xe3\x80\x91").arg(tile.toString()));
    update();
}

void MahjongWidget::updateActionButtons() {
    if (!m_room || !m_room->mahjong()) {
        m_drawButton->setEnabled(false);
        m_pengButton->setEnabled(false);
        m_chiButton->setEnabled(false);
        m_mingGangButton->setEnabled(false);
        m_anGangButton->setEnabled(false);
        m_jiaGangButton->setEnabled(false);
        m_winButton->setEnabled(false);
        m_winByDiscardButton->setEnabled(false);
        return;
    }
    
    auto game = m_room->mahjong();
    const auto &players = m_room->players();
    
    int currentIdx = game->currentPlayerIndex();
    if (currentIdx >= 0 && currentIdx < players.size()) {
        const QString &currentUser = players[currentIdx];
        
        m_drawButton->setEnabled(false); // 自动摸牌
        m_pengButton->setEnabled(game->canPeng(currentUser));
        m_chiButton->setEnabled(game->canChi(currentUser));
        m_mingGangButton->setEnabled(game->canMingGang(currentUser));
        m_anGangButton->setEnabled(game->canAnGang(currentUser));
        m_jiaGangButton->setEnabled(game->canJiaGang(currentUser));
        m_winButton->setEnabled(game->canWin(currentUser));
        m_winByDiscardButton->setEnabled(game->canWinByDiscard(currentUser));
    } else {
        m_drawButton->setEnabled(false);
        m_pengButton->setEnabled(false);
        m_chiButton->setEnabled(false);
        m_mingGangButton->setEnabled(false);
        m_anGangButton->setEnabled(false);
        m_jiaGangButton->setEnabled(false);
        m_winButton->setEnabled(false);
        m_winByDiscardButton->setEnabled(false);
    }
    
    // 更新按钮文本为当前玩家
    if (currentIdx >= 0 && currentIdx < players.size()) {
        const QString playerTag = players[currentIdx];
        m_pengButton->setText(QStringLiteral("碰(%1)").arg(playerTag));
        m_chiButton->setText(QStringLiteral("吃(%1)").arg(playerTag));
        m_mingGangButton->setText(QStringLiteral("明杠(%1)").arg(playerTag));
        m_anGangButton->setText(QStringLiteral("暗杠(%1)").arg(playerTag));
        m_jiaGangButton->setText(QStringLiteral("加杠(%1)").arg(playerTag));
        m_winButton->setText(QStringLiteral("自摸(%1)").arg(playerTag));
        m_winByDiscardButton->setText(QStringLiteral("胡牌(%1)").arg(playerTag));
    } else {
        m_pengButton->setText(QStringLiteral("碰"));
        m_chiButton->setText(QStringLiteral("吃"));
        m_mingGangButton->setText(QStringLiteral("明杠"));
        m_anGangButton->setText(QStringLiteral("暗杠"));
        m_jiaGangButton->setText(QStringLiteral("加杠"));
        m_winButton->setText(QStringLiteral("自摸"));
        m_winByDiscardButton->setText(QStringLiteral("胡牌"));
    }
}

void MahjongWidget::mousePressEvent(QMouseEvent *event) {
    if (!m_room || !m_room->mahjong()) {
        QWidget::mousePressEvent(event);
        return;
    }
    
    auto game = m_room->mahjong();
    const auto &players = m_room->players();
    
    // 检测每个玩家的手牌
    for (int i = 0; i < players.size(); ++i) {
        const QString pid = players[i];
        const auto rects = m_handTileRects.value(pid);
        for (int j = 0; j < rects.size(); ++j) {
            if (rects[j].contains(event->pos())) {
                onDiscardTile(pid, j);
                return;
            }
        }
    }
    QWidget::mousePressEvent(event);
}

void MahjongWidget::paintEvent(QPaintEvent *event) {
    Q_UNUSED(event);
    QPainter p(this);
    p.setRenderHint(QPainter::Antialiasing);
    
    // 背景
    p.fillRect(rect(), QColor(10, 95, 10));

    if (!m_room || !m_room->mahjong()) {
        p.setPen(Qt::white);
        QFont font = p.font();
        font.setPointSize(16);
        p.setFont(font);
        p.drawText(rect(), Qt::AlignCenter, QString::fromUtf8("\xe8\xaf\xb7\xe5\x9c\xa8\xe8\x8f\x9c\xe5\x8d\x95\xe5\x88\x9b\xe5\xbb\xba\xe6\x88\xbf\xe9\x97\xb4\xe5\xb9\xb6\xe5\xbc\x80\xe5\xa7\x8b\xe6\xb8\xb8\xe6\x88\x8f"));
        return;
    }

    auto game = m_room->mahjong();
    const auto &players = m_room->players();
    
    if (players.size() < 4) return;

    // 计算四个区域
    int w = width();
    int h = height() - 100; // 减去顶部癞子区域(40)和底部操作区(60)
    int centerSize = qMin(w, h) * 0.4; // 中央区域大小
    
    // 底部玩家区域 (U1)
    QRect bottomArea(0, h - 180 + 40, w, 180);
    // 顶部玩家区域 (U3)
    QRect topArea(0, 40, w, 180);
    // 左侧玩家区域 (U4)
    QRect leftArea(0, 220, 250, h - 400);
    // 右侧玩家区域 (U2)
    QRect rightArea(w - 250, 220, 250, h - 400);
    // 中央出牌区域
    QRect centerArea((w - centerSize) / 2, (h - centerSize) / 2 + 40, centerSize, centerSize);
    
    // 绘制中央区域边框
    p.setPen(QPen(QColor(200, 200, 200, 100), 2, Qt::DashLine));
    p.drawRect(centerArea);
    
    // 绘制四个玩家区域
    drawBottomPlayer(p, bottomArea, players[0]); // U1
    drawRightPlayer(p, rightArea, players[1]);   // U2
    drawTopPlayer(p, topArea, players[2]);       // U3
    drawLeftPlayer(p, leftArea, players[3]);     // U4
}

void MahjongWidget::drawBottomPlayer(QPainter &p, const QRect &area, const QString &userId) {
    auto game = m_room->mahjong();
    const auto &hand = game->handOf(userId);
    const auto &melds = game->meldsOf(userId);
    const auto &discards = game->riverOf(userId);
    bool isCurrentPlayer = (game->currentPlayerIndex() == 0);
    
    // 绘制玩家名称
    p.setPen(isCurrentPlayer ? Qt::yellow : Qt::white);
    QFont font = p.font();
    font.setPointSize(14);
    font.setBold(isCurrentPlayer);
    p.setFont(font);
    QString playerName = userId + (isCurrentPlayer ? QString::fromUtf8(" (\xe5\xbd\x93\xe5\x89\x8d)") : "");
    p.drawText(area.left() + 10, area.top() + 20, playerName);
    
    // 绘制副露（左侧）
    int meldX = area.left() + 10;
    int meldY = area.top() + 40;
    drawMelds(p, melds, meldX, meldY, true);
    
    // 绘制手牌（中下方，可点击）
    int handY = area.bottom() - 70;
    int handX = (area.width() - hand.size() * 45) / 2 + area.left();
    m_handTileRects[userId] = drawHand(p, hand, handX, handY, true, true);
    
    // 绘制出牌区（中央上方）
    int discardAreaX = area.left() + area.width() / 2 - 150;
    int discardAreaY = area.top() + 50;
    drawDiscardArea(p, discards, discardAreaX, discardAreaY, 300, 60);
}

void MahjongWidget::drawTopPlayer(QPainter &p, const QRect &area, const QString &userId) {
    auto game = m_room->mahjong();
    const auto &hand = game->handOf(userId);
    const auto &melds = game->meldsOf(userId);
    const auto &discards = game->riverOf(userId);
    bool isCurrentPlayer = (game->currentPlayerIndex() == 2);
    
    // 绘制玩家名称
    p.setPen(isCurrentPlayer ? Qt::yellow : Qt::white);
    QFont font = p.font();
    font.setPointSize(14);
    font.setBold(isCurrentPlayer);
    p.setFont(font);
    QString playerName = userId + (isCurrentPlayer ? QString::fromUtf8(" (\xe5\xbd\x93\xe5\x89\x8d)") : "");
    p.drawText(area.left() + 10, area.bottom() - 10, playerName);
    
    // 绘制副露
    int meldX = area.left() + 10;
    int meldY = area.bottom() - 70;
    drawMelds(p, melds, meldX, meldY, true);
    
    // 绘制手牌（中上方，背面）
    int handY = area.top() + 20;
    int handX = (area.width() - hand.size() * 45) / 2 + area.left();
    m_handTileRects[userId] = drawHand(p, hand, handX, handY, true, true);
    
    // 绘制出牌区
    int discardAreaX = area.left() + area.width() / 2 - 150;
    int discardAreaY = area.top() + 80;
    drawDiscardArea(p, discards, discardAreaX, discardAreaY, 300, 60);
}

void MahjongWidget::drawLeftPlayer(QPainter &p, const QRect &area, const QString &userId) {
    auto game = m_room->mahjong();
    const auto &hand = game->handOf(userId);
    const auto &melds = game->meldsOf(userId);
    const auto &discards = game->riverOf(userId);
    bool isCurrentPlayer = (game->currentPlayerIndex() == 3);
    
    // 绘制玩家名称（竖向）
    p.setPen(isCurrentPlayer ? Qt::yellow : Qt::white);
    QFont font = p.font();
    font.setPointSize(14);
    font.setBold(isCurrentPlayer);
    p.setFont(font);
    QString playerName = userId + (isCurrentPlayer ? QString::fromUtf8(" (\xe5\xbd\x93\xe5\x89\x8d)") : "");
    p.save();
    p.translate(area.left() + 20, area.top() + 20);
    p.rotate(90);
    p.drawText(0, 0, playerName);
    p.restore();
    
    // 绘制副露
    drawMelds(p, melds, area.left() + 10, area.top() + 100, false);
    
    // 绘制手牌（竖向明牌）
    int handX = area.left() + 50;
    int handY = area.top() + (area.height() - hand.size() * 30) / 2;
    m_handTileRects[userId] = drawHand(p, hand, handX, handY, false, true);
    
    // 绘制出牌区
    drawDiscardArea(p, discards, area.right() - 120, area.top() + 50, 100, area.height() - 100);
}

void MahjongWidget::drawRightPlayer(QPainter &p, const QRect &area, const QString &userId) {
    auto game = m_room->mahjong();
    const auto &hand = game->handOf(userId);
    const auto &melds = game->meldsOf(userId);
    const auto &discards = game->riverOf(userId);
    bool isCurrentPlayer = (game->currentPlayerIndex() == 1);
    
    // 绘制玩家名称（竖向）
    p.setPen(isCurrentPlayer ? Qt::yellow : Qt::white);
    QFont font = p.font();
    font.setPointSize(14);
    font.setBold(isCurrentPlayer);
    p.setFont(font);
    QString playerName = userId + (isCurrentPlayer ? QString::fromUtf8(" (\xe5\xbd\x93\xe5\x89\x8d)") : "");
    p.save();
    p.translate(area.right() - 20, area.top() + 20);
    p.rotate(90);
    p.drawText(0, 0, playerName);
    p.restore();
    
    // 绘制副露
    drawMelds(p, melds, area.right() - 70, area.top() + 100, false);
    
    // 绘制手牌（竖向，背面）
    int handX = area.left() + 20;
    int handY = area.top() + (area.height() - hand.size() * 30) / 2;
    m_handTileRects[userId] = drawHand(p, hand, handX, handY, false, true);
    
    // 绘制出牌区
    drawDiscardArea(p, discards, area.left() + 20, area.top() + 50, 100, area.height() - 100);
}

QVector<QRect> MahjongWidget::drawHand(QPainter &p, const QVector<MahjongTile> &hand, 
                                        int x, int y, bool horizontal, bool faceUp) {
    QVector<QRect> rects;
    const int tileW = horizontal ? 40 : 30;
    const int tileH = horizontal ? 60 : 40;
    const int spacing = horizontal ? 5 : 3;
    
    for (int i = 0; i < hand.size(); ++i) {
        int tx = horizontal ? (x + i * (tileW + spacing)) : x;
        int ty = horizontal ? y : (y + i * (tileH + spacing));
        
        QRect tileRect(tx, ty, tileW, tileH);
        rects.push_back(tileRect);
        
        // 绘制牌背景
        if (faceUp && m_hasLaizi && hand[i] == m_laiziTile) {
            p.fillRect(tileRect, QColor(255, 215, 0)); // 金色表示癞子
            p.setPen(QPen(Qt::red, 2));
        } else {
            p.fillRect(tileRect, Qt::white);
            p.setPen(QPen(Qt::black, 2));
        }
        p.drawRect(tileRect);
        
        // 绘制牌面
        p.setPen(Qt::black);
        QFont tileFont = p.font();
        tileFont.setPointSize(horizontal ? 10 : 8);
        p.setFont(tileFont);
        p.drawText(tileRect, Qt::AlignCenter, hand[i].toString());
    }
    
    return rects;
}

void MahjongWidget::drawDiscardArea(QPainter &p, const QVector<MahjongTile> &discards, 
                                     int x, int y, int width, int height) {
    if (discards.isEmpty()) return;
    
    const int tileSize = 25;
    const int spacing = 3;
    const int cols = width / (tileSize + spacing);
    
    for (int i = 0; i < discards.size() && i < 30; ++i) {
        int col = i % cols;
        int row = i / cols;
        int tx = x + col * (tileSize + spacing);
        int ty = y + row * (tileSize + spacing);
        
        if (ty + tileSize > y + height) break; // 超出区域
        
        QRect tileRect(tx, ty, tileSize, tileSize);
        p.fillRect(tileRect, QColor(200, 200, 200, 150));
        p.setPen(QPen(Qt::gray, 1));
        p.drawRect(tileRect);
        
        p.setPen(Qt::darkGray);
        QFont font = p.font();
        font.setPointSize(7);
        p.setFont(font);
        p.drawText(tileRect, Qt::AlignCenter, discards[i].toString());
    }
}

void MahjongWidget::drawMelds(QPainter &p, const QVector<Meld> &melds, 
                               int x, int y, bool horizontal) {
    if (melds.isEmpty()) return;
    
    const int tileW = 30;
    const int tileH = 40;
    const int groupSpacing = 10;
    int currentX = x;
    int currentY = y;
    
    for (const auto &meld : melds) {
        // 绘制副露类型标签
        p.setPen(Qt::cyan);
        QFont font = p.font();
        font.setPointSize(8);
        p.setFont(font);
        
        QString meldType;
        switch (meld.type) {
        case MeldType::Peng: meldType = QString::fromUtf8("\xe7\xa2\xb0"); break;
        case MeldType::Chi: meldType = QString::fromUtf8("\xe5\x90\x83"); break;
        case MeldType::MingGang: meldType = QString::fromUtf8("\xe6\x98\x8e\xe6\x9d\xa0"); break;
        case MeldType::AnGang: meldType = QString::fromUtf8("\xe6\x9a\x97\xe6\x9d\xa0"); break;
        case MeldType::JiaGang: meldType = QString::fromUtf8("\xe5\x8a\xa0\xe6\x9d\xa0"); break;
        }
        
        if (horizontal) {
            p.drawText(currentX, y - 5, meldType);
        } else {
            p.save();
            p.translate(x - 5, currentY);
            p.rotate(90);
            p.drawText(0, 0, meldType);
            p.restore();
        }
        
        // 绘制副露牌
        for (int i = 0; i < meld.tiles.size(); ++i) {
            QRect tileRect;
            if (horizontal) {
                tileRect = QRect(currentX + i * (tileW + 2), y, tileW, tileH);
            } else {
                tileRect = QRect(x, currentY + i * (tileH + 2), tileW, tileH);
            }
            
            p.fillRect(tileRect, QColor(173, 216, 230)); // 淡蓝色
            p.setPen(QPen(Qt::blue, 1));
            p.drawRect(tileRect);
            
            p.setPen(Qt::darkBlue);
            font.setPointSize(9);
            p.setFont(font);
            p.drawText(tileRect, Qt::AlignCenter, meld.tiles[i].toString());
        }
        
        if (horizontal) {
            currentX += meld.tiles.size() * (tileW + 2) + groupSpacing;
        } else {
            currentY += meld.tiles.size() * (tileH + 2) + groupSpacing;
        }
    }
}

int MahjongWidget::getPlayerAreaIndex(const QString &userId) const {
    if (!m_room) return -1;
    const auto &players = m_room->players();
    for (int i = 0; i < players.size(); ++i) {
        if (players[i] == userId) return i;
    }
    return -1;
}
