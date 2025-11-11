#include "mainwindow.h"
#include "mahjongwidget.h"

#include <QMenuBar>
#include <QAction>

MainWindow::MainWindow(QWidget *parent)
    : QMainWindow(parent), m_widget(new MahjongWidget(this))
{
    setWindowTitle(QStringLiteral("四人麻将 - Demo"));
    setCentralWidget(m_widget);

    auto *gameMenu = menuBar()->addMenu(QStringLiteral("游戏"));
    auto *createRoomAction = new QAction(QStringLiteral("创建房间"), this);
    auto *startAction = new QAction(QStringLiteral("开始游戏"), this);

    gameMenu->addAction(createRoomAction);
    gameMenu->addAction(startAction);

    connect(createRoomAction, &QAction::triggered, m_widget, &MahjongWidget::createDemoRoom);
    connect(startAction, &QAction::triggered, m_widget, &MahjongWidget::startDemoGame);
}

MainWindow::~MainWindow() {}
