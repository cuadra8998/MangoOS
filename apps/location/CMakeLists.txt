# SPDX-License-Identifier: GPL-3.0-or-later
# MangoOS Location Services: GeoClue's agent. The first time an app asks
# for the computer's location, macOS 26's alert asks the person
# ("“App” would like to use your current location", Don't Allow / Allow),
# and the answer is kept. The menu bar's location arrow is the privacy
# indicator's (desktop/plasmoids/org.mangoos.privacy).
cmake_minimum_required(VERSION 3.20)
project(mangoos-location-agent VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui DBus Qml Quick)
find_package(KF6Service REQUIRED)
include(GNUInstallDirs)

# macOS 26's alert panel, shared with MangoOS's other alerts.
set(shared_alert ${CMAKE_CURRENT_SOURCE_DIR}/../alert/qml/MacAlert.qml)
set(shared_caution ${CMAKE_CURRENT_SOURCE_DIR}/../alert/qml/caution.svg)
set_source_files_properties(${shared_alert} PROPERTIES QT_RESOURCE_ALIAS qml/MacAlert.qml)
set_source_files_properties(${shared_caution} PROPERTIES QT_RESOURCE_ALIAS qml/caution.svg)
add_executable(mangoos-location-agent src/main.cpp)
qt_add_resources(mangoos-location-agent qml PREFIX / FILES qml/LocationAlert.qml ${shared_alert} ${shared_caution})
target_link_libraries(mangoos-location-agent PRIVATE Qt6::Core Qt6::Gui Qt6::DBus Qt6::Qml Qt6::Quick KF6::Service)

install(TARGETS mangoos-location-agent RUNTIME DESTINATION ${CMAKE_INSTALL_LIBEXECDIR})
install(FILES mangoos-location-agent.desktop DESTINATION ${CMAKE_INSTALL_FULL_SYSCONFDIR}/xdg/autostart)
install(FILES org.mangoos.LocationAgent.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES org.mangoos.LocationAgent.service DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)
# GeoClue only takes an agent it lists.
install(FILES 90-mangoos-location-agent.conf DESTINATION ${CMAKE_INSTALL_FULL_SYSCONFDIR}/geoclue/conf.d)
