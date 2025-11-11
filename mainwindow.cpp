#include "mainwindow.h"
#include "mahjongwidget.h"

#include <QMenuBar>
#include <QAction>

MainWindow::MainWindow(QWidget *parent)
    : QMainWindow(parent), m_widget(new MahjongWidget(this))
{
    setWindowTitle(QString::fromUtf8("\xe5\x9b\x9b\xe4\xba\xba\xe9\xba\xbb\xe5\xb0\x86 - Demo"));
    setCentralWidget(m_widget);

    auto *gameMenu = menuBar()->addMenu(QString::fromUtf8("\xe6\xb8\xb8\xe6\x88\x8f"));
    auto *createRoomAction = new QAction(QString::fromUtf8("\xe5\x88\x9b\xe5\xbb\xba\xe6\x88\xbf\xe9\x97\xb4"), this);
    auto *startAction = new QAction(QString::fromUtf8("\xe5\xbc\x80\xe5\xa7\x8b\xe6\xb8\xb8\xe6\x88\x8f"), this);

    gameMenu->addAction(createRoomAction);
    gameMenu->addAction(startAction);

    connect(createRoomAction, &QAction::triggered, m_widget, &MahjongWidget::createDemoRoom);
    connect(startAction, &QAction::triggered, m_widget, &MahjongWidget::startDemoGame);
}

MainWindow::~MainWindow() {}
