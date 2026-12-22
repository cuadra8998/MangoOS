# SPDX-License-Identifier: GPL-2.0-or-later
# MangoOS Vibrancy: a KWin effect that draws the volume/brightness HUD's
# symbols and dots as light added to the glass (macOS's plus-lighter).
cmake_minimum_required(VERSION 3.16)
project(mangoos_vibrancy)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${CMAKE_MODULE_PATH} ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
# KWin's own link interface names Widgets, DBus and the rest.
find_package(Qt6 6.6 CONFIG REQUIRED COMPONENTS Core Gui DBus Widgets OpenGL Network Xml UiTools Quick)
find_package(KF6 REQUIRED COMPONENTS CoreAddons)
find_package(KWin REQUIRED COMPONENTS kwin)
add_library(mangoos_vibrancy MODULE vibrancy.cpp vibrancy.qrc)
target_link_libraries(mangoos_vibrancy PRIVATE KWin::kwin Qt6::Core Qt6::Gui KF6::CoreAddons)
install(TARGETS mangoos_vibrancy DESTINATION ${KDE_INSTALL_LIBDIR}/qt6/plugins/kwin/effects/plugins) # where KWin looks
