# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.20)
project(mangoos-pantry VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 DBus Network)
find_package(KF6KIO REQUIRED)
find_package(KF6CoreAddons REQUIRED)
find_package(KF6Config REQUIRED)
find_package(KF6Service REQUIRED)
find_package(KF6Solid REQUIRED)
find_package(KF6I18n REQUIRED)

add_executable(mangoos-pantry
    src/main.cpp src/pantrybus.h src/foldermodel.cpp src/placesmodel.cpp src/thumbnails.cpp src/pantryhost.cpp src/localdrop.cpp src/ldhttp.cpp src/multidroplink.cpp src/wallpaperink.cpp src/folderlooks.cpp src/windowbuttons.h
    resources.qrc)
target_link_libraries(mangoos-pantry PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus Qt6::Network
    KF6::KIOCore KF6::KIOGui KF6::KIOWidgets KF6::KIOFileWidgets KF6::CoreAddons KF6::ConfigCore KF6::Service KF6::Solid KF6::I18n)

include(GNUInstallDirs)
install(TARGETS mangoos-pantry RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
# Pantry starts with the session and stays running (it is the desktop).
install(FILES mangoos-pantry-autostart.desktop DESTINATION ${CMAKE_INSTALL_FULL_SYSCONFDIR}/xdg/autostart RENAME mangoos-pantry.desktop)
install(FILES sounds/move-to-trash.wav sounds/drop.wav DESTINATION ${CMAKE_INSTALL_DATADIR}/mangoos/sounds)
install(FILES org.mangoos.Pantry.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
