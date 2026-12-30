# SPDX-License-Identifier: GPL-2.0-or-later
# MangoOS Green Button: click and hold a window's green button and the
# tiling menu (apps/tiling-menu) opens under it, as on macOS 26.
cmake_minimum_required(VERSION 3.16)
project(mangoos_greenbutton)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${CMAKE_MODULE_PATH} ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
# KWin's own link interface names Widgets, DBus and the rest.
find_package(Qt6 6.6 CONFIG REQUIRED COMPONENTS Core Gui DBus Widgets OpenGL Network Xml UiTools Quick)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config)
find_package(KWin REQUIRED COMPONENTS kwin)
add_library(mangoos_greenbutton MODULE greenbutton.cpp)
target_link_libraries(mangoos_greenbutton PRIVATE KWin::kwin Qt6::Core Qt6::Gui Qt6::DBus KF6::CoreAddons KF6::ConfigCore)
install(TARGETS mangoos_greenbutton DESTINATION ${KDE_INSTALL_LIBDIR}/qt6/plugins/kwin/effects/plugins) # where KWin looks
