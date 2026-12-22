# SPDX-License-Identifier: GPL-2.0-or-later
# MangoOS App IDs: windows of a Flatpak app that don't say which app they
# are get the Flatpak's name, so the Dock shows them on the app's own icon.
cmake_minimum_required(VERSION 3.16)
project(mangoos_appids)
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
add_library(mangoos_appids MODULE appids.cpp)
target_link_libraries(mangoos_appids PRIVATE KWin::kwin Qt6::Core KF6::CoreAddons)
install(TARGETS mangoos_appids DESTINATION ${KDE_INSTALL_LIBDIR}/qt6/plugins/kwin/effects/plugins) # where KWin looks
