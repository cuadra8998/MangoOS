# MangoOS password dialog: the macOS 26 "… is trying to …" sheet for Plasma's
# polkit agent. A small library loaded into the agent (LD_PRELOAD, see
# plasma-polkit-agent.conf) whose compiled-in resources are registered before
# the agent's own, so qrc:/qml/QuickAuthDialog.qml is MangoOS's. The agent's
# C++ (and its password checking) is untouched.
cmake_minimum_required(VERSION 3.20)
project(mangoos-auth-dialog VERSION 0.1 LANGUAGES CXX)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Qml)
include(GNUInstallDirs)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOMOC ON)

add_library(mangoos-auth-dialog SHARED preload.cpp resources.qrc)
target_link_libraries(mangoos-auth-dialog PRIVATE Qt6::Core Qt6::Qml)

install(TARGETS mangoos-auth-dialog LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}/mangoos)
install(FILES plasma-polkit-agent.conf
        DESTINATION ${CMAKE_INSTALL_PREFIX}/lib/systemd/user/plasma-polkit-agent.service.d
        RENAME mangoos-auth-dialog.conf)
