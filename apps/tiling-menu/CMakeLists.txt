# SPDX-License-Identifier: GPL-3.0-or-later
# MangoOS: macOS 26's green-button menu. The KWin script (kwin-script/) sees
# the pointer rest on a window's green button and asks this app, over DBus,
# to show the menu there; a chosen layout goes back to the script as one of
# its shortcuts.
cmake_minimum_required(VERSION 3.20)
project(mangoos-tiling-menu VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
find_package(KF6WindowSystem REQUIRED)
include(GNUInstallDirs)

add_executable(mangoos-tiling-menu src/main.cpp resources.qrc)
target_link_libraries(mangoos-tiling-menu PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::WindowSystem)

install(TARGETS mangoos-tiling-menu RUNTIME DESTINATION ${CMAKE_INSTALL_LIBEXECDIR})
configure_file(org.mangoos.TilingMenu.service.in org.mangoos.TilingMenu.service @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.mangoos.TilingMenu.service DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)
install(DIRECTORY kwin-script/ DESTINATION ${CMAKE_INSTALL_DATADIR}/kwin/scripts/mangoos_tiling)
