cmake_minimum_required(VERSION 3.16)
project(mangoos-system-settings VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(QT_MAJOR_VERSION 6)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${CMAKE_MODULE_PATH} ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(KDECMakeSettings)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 DBus)
find_package(KF6 REQUIRED COMPONENTS CoreAddons KCMUtils I18n Config)

add_executable(mangoos-system-settings
    src/main.cpp
    src/modulehost.cpp
    src/fingerid.cpp
    src/fingerid.h
    src/modulehost.h
    src/settingsbus.h
    src/windowbuttons.h
    resources.qrc
)
target_link_libraries(mangoos-system-settings PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus
    KF6::CoreAddons KF6::KCMUtils KF6::KCMUtilsQuick KF6::I18n KF6::ConfigCore
    crypt
)

install(TARGETS mangoos-system-settings DESTINATION ${KDE_INSTALL_BINDIR})
install(FILES org.mangoos.SystemSettings.desktop DESTINATION ${KDE_INSTALL_APPDIR})
