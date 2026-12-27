# SPDX-License-Identifier: GPL-2.0-or-later
# MangoOS Text Replacements: macOS's Keyboard > Text Replacements, typed out
# key by key (for boxes that don't allow pasting).
cmake_minimum_required(VERSION 3.16)
project(mangoos_textreplace)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${CMAKE_MODULE_PATH} ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)
include(KDECompilerSettings NO_POLICY_SCOPE)
# KWin's own link interface names Widgets, DBus and the rest.
find_package(Qt6 6.6 CONFIG REQUIRED COMPONENTS Core Gui DBus Widgets OpenGL Network Xml UiTools Quick Qml)
find_package(KF6 REQUIRED COMPONENTS CoreAddons Config)
find_package(KWin REQUIRED COMPONENTS kwin)
find_package(PkgConfig REQUIRED)
pkg_check_modules(XKB REQUIRED IMPORTED_TARGET xkbcommon)
add_library(mangoos_textreplace MODULE textreplace.cpp)
target_link_libraries(mangoos_textreplace PRIVATE KWin::kwin Qt6::Core Qt6::Gui Qt6::DBus KF6::CoreAddons KF6::ConfigCore PkgConfig::XKB)
install(TARGETS mangoos_textreplace DESTINATION ${KDE_INSTALL_LIBDIR}/qt6/plugins/kwin/effects/plugins) # where KWin looks

# The logic's tests (textreplace_logic.h), run at image build: no KWin needed.
add_executable(textreplace-test tests/textreplace-test.cpp)
target_link_libraries(textreplace-test PRIVATE Qt6::Core PkgConfig::XKB)

# The suggestion under a typed keyword (bubble/): started over DBus.
set(CMAKE_AUTORCC ON)
add_executable(mangoos-textreplace-bubble bubble/main.cpp bubble/bubble.qrc)
target_link_libraries(mangoos-textreplace-bubble PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus)
install(TARGETS mangoos-textreplace-bubble RUNTIME DESTINATION ${KDE_INSTALL_LIBEXECDIR})
configure_file(bubble/org.mangoos.TextReplace.service.in org.mangoos.TextReplace.service @ONLY)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.mangoos.TextReplace.service DESTINATION ${KDE_INSTALL_DBUSSERVICEDIR})
