# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.20)
project(mangoos-system-information VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 DBus)

add_executable(mangoos-system-information src/main.cpp src/reports.cpp src/reports.h src/windowbuttons.h resources.qrc)
target_link_libraries(mangoos-system-information PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus)
target_compile_definitions(mangoos-system-information PRIVATE
    DATA_SCRIPT="${CMAKE_INSTALL_PREFIX}/libexec/mangoos/system-information-data")

include(GNUInstallDirs)
install(TARGETS mangoos-system-information RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(PROGRAMS data/system-information-data.py DESTINATION ${CMAKE_INSTALL_LIBEXECDIR}/mangoos RENAME system-information-data)
install(FILES org.mangoos.SystemInformation.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# Tahoe's System Information icon with MangoOS's mango on the chip.
foreach(size 32 48 64 128 256 512)
    install(FILES icons/${size}.png DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/${size}x${size}/apps
            RENAME org.mangoos.SystemInformation.png)
endforeach()
