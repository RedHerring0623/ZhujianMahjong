#include "mahjongwidget.h"
#include "gamemanager.h"
#include "mahjonggame.h"

#include <QPainter>
#include <QIntValidator>
#include <QHBoxLayout>

MahjongWidget::MahjongWidget(QWidget *parent)
    : QWidget(parent), m_input(nullptr), m_discardButton(nullptr), m_mainLayout(nullptr) {
    setupControls();
}

MahjongWidget::~MahjongWidget() {}

void MahjongWidget::createDemoRoom() {
    auto &mgr = GameManager::instance();
    m_room = mgr.createRoom(QStringLiteral("room-1"));
    // 添加四个演示用户ID
    m_room->join(QStringLiteral("U1"));
    m_room->join(QStringLiteral("U2"));
    m_room->join(QStringLiteral("U3"));
    m_room->join(QStringLiteral("U4"));
    update();
}

void MahjongWidget::startDemoGame() {
    if (!m_room) return;
    if (m_room->startGame()) {
        m_discardLog.clear();
        connectGameSignals();
        update();
    }
}

void MahjongWidget::setupControls() {
    m_mainLayout = new QVBoxLayout();
    m_mainLayout->setContentsMargins(8, 8, 8, 8);
    m_mainLayout->setSpacing(8);
    setLayout(m_mainLayout);

    // 顶部控制条
    auto *controls = new QWidget(this);
    auto *controlsLayout = new QHBoxLayout(controls);
    controlsLayout->setContentsMargins(0, 0, 0, 0);

    m_input = new QLineEdit(controls);
    m_input->setPlaceholderText(QStringLiteral("输入当前玩家手牌索引（数字）"));
    m_input->setValidator(new QIntValidator(0, 100, m_input));

    m_discardButton = new QPushButton(QStringLiteral("出牌"), controls);
    m_drawButton = new QPushButton(QStringLiteral("摸牌"), controls);

    controlsLayout->addWidget(m_input);
    controlsLayout->addWidget(m_drawButton);
    controlsLayout->addWidget(m_discardButton);

    m_mainLayout->addWidget(controls);
    // 画布区域自动占满剩余空间（通过 paintEvent 绘制）

    connect(m_discardButton, &QPushButton::clicked, this, &MahjongWidget::discardByInput);
    connect(m_drawButton, &QPushButton::clicked, this, &MahjongWidget::drawByButton);
}

void MahjongWidget::discardByInput() {
    if (!m_room || !m_room->mahjong()) return;
    bool ok = false;
    int idx = m_input->text().toInt(&ok);
    if (!ok) return;

    // 当前玩家按照索引弃牌
    if (m_room->discardTile(idx)) {
        update();
    }
}

void MahjongWidget::drawByButton() {
    if (!m_room || !m_room->mahjong()) return;
    if (m_room->drawTile()) {
        update();
    }
}

void MahjongWidget::connectGameSignals() {
    auto game = m_room->mahjong();
    if (!game) return;
    connect(game.get(), &MahjongGame::tileDiscarded, this, &MahjongWidget::onTileDiscarded);
}

void MahjongWidget::onTileDiscarded(const QString &userId, const MahjongTile &tile) {
    const QString entry = userId + QStringLiteral(" 打出 ") + tile.toString();
    m_discardLog.push_back(entry);
    update();
}

void MahjongWidget::paintEvent(QPaintEvent *event) {
    Q_UNUSED(event);
    QPainter p(this);
    p.fillRect(rect(), QColor(0, 100, 0));
    p.setPen(Qt::white);

    if (!m_room || !m_room->mahjong()) {
        p.drawText(rect(), Qt::AlignCenter, QStringLiteral("请在菜单创建房间并开始游戏"));
        return;
    }

    auto game = m_room->mahjong();
    const auto &players = m_room->players();

    // 显示所有玩家的明牌（行排列）
    const int margin = 20;
    const int spacing = 24;

    // 当前玩家标识
    const int currentIndex = game->currentPlayerIndex();

    for (int i = 0; i < players.size(); ++i) {
        const QString &pid = players[i];
        const auto &hand = game->handOf(pid);
        const QString pidText = pid.isNull() ? QString("") : pid;
        QString header = pidText + QStringLiteral(": ");
        if (i == currentIndex) header = QStringLiteral("*") + header; // 高亮当前玩家
        p.drawText(margin, margin + i * spacing, header);
        int x = margin + 100;
        for (int j = 0; j < hand.size(); ++j) {
            const QString tileText = QStringLiteral("[%1]%2").arg(j).arg(hand[j].toString());
            p.drawText(x, margin + i * spacing, tileText);
            x += 64; // 简单水平间距
        }

        // 动作提示（暗杠、胡）
        int actionX = x + 16;
        QString actions;
        if (game->canConcealedKong(pid)) actions += QStringLiteral("[可暗杠] ");
        if (game->canWin(pid)) actions += QStringLiteral("[可胡] ");
        if (!actions.isEmpty()) {
            p.drawText(actionX, margin + i * spacing, actions);
        }
    }

    // 右侧显示出牌记录
    int logX = width() - 260;
    p.drawText(logX, margin, QStringLiteral("出牌记录:"));
    for (int k = 0; k < m_discardLog.size(); ++k) {
        p.drawText(logX, margin + (k + 1) * spacing, m_discardLog[k]);
    }
}
