# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.20)
project(mangoos-dock VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
find_package(KF6Service REQUIRED)
find_package(KF6KIO REQUIRED)

add_executable(mangoos-dock src/main.cpp src/dockhost.cpp resources.qrc)
target_link_libraries(mangoos-dock PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::Service KF6::KIOGui)

include(GNUInstallDirs)
install(TARGETS mangoos-dock RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES sounds/dock-poof.wav DESTINATION ${CMAKE_INSTALL_DATADIR}/mangoos/sounds)
install(FILES dock-apps.default DESTINATION ${CMAKE_INSTALL_DATADIR}/mangoos)
install(FILES org.mangoos.Dock.desktop org.mangoos.Launchpad.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# Starts with the session (the image installs it under /etc/xdg/autostart).
install(FILES mangoos-dock-autostart.desktop DESTINATION ${CMAKE_INSTALL_FULL_SYSCONFDIR}/xdg/autostart RENAME org.mangoos.Dock.desktop)
