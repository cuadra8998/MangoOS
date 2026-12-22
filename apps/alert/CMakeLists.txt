# SPDX-License-Identifier: GPL-3.0-or-later
# MangoOS alerts: macOS 26's alert panel (qml/MacAlert.qml), used by
# "The window is not responding" (this app, which stands in for KWin's
# kwin_killer_helper) and by the Shut Down / Restart / Log Out prompt (the
# Tahoe look-and-feel's logout screen imports it from /usr/share/mangoos/alert).
cmake_minimum_required(VERSION 3.20)
project(mangoos-alert VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick)
find_package(KF6Service REQUIRED)
include(GNUInstallDirs)

add_executable(mangoos-not-responding src/main.cpp resources.qrc)
target_link_libraries(mangoos-not-responding PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick KF6::Service)

install(TARGETS mangoos-not-responding RUNTIME DESTINATION ${CMAKE_INSTALL_LIBEXECDIR})
install(FILES qml/MacAlert.qml qml/caution.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/mangoos/alert)
install(FILES org.mangoos.NotResponding.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
