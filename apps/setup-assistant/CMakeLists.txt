# SPDX-License-Identifier: GPL-3.0-or-later
cmake_minimum_required(VERSION 3.20)
project(mangoos-setup-assistant VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 DBus)

add_executable(mangoos-setup-assistant src/main.cpp src/setup.cpp src/setup.h src/recovery.cpp src/recovery.h src/networkagent.cpp src/networkagent.h)
# Every screen, part and symbol under qml/, served from qrc:/qml/.
file(GLOB_RECURSE qml_files CONFIGURE_DEPENDS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} qml/*)
qt_add_resources(mangoos-setup-assistant screens PREFIX "/" FILES ${qml_files})
# MangoOS's own alert panel (apps/alert) and logo (desktop/branding), used
# by Recovery as they are, so they stay the same as everywhere else.
set(shared_alert ${CMAKE_CURRENT_SOURCE_DIR}/../alert/qml/MacAlert.qml)
set(shared_caution ${CMAKE_CURRENT_SOURCE_DIR}/../alert/qml/caution.svg)
set(shared_logo ${CMAKE_CURRENT_SOURCE_DIR}/../../desktop/branding/mangoos-logo.svg)
# In the image build desktop/ is already installed in /usr/share/mangoos.
if(NOT EXISTS ${shared_logo})
    set(shared_logo /usr/share/mangoos/branding/mangoos-logo.svg)
endif()
# The menu bar's battery and cellular bars, as the lock screen has them.
set(shared_battery ${CMAKE_CURRENT_SOURCE_DIR}/../../desktop/lockscreen/MangoBattery.qml)
set(shared_cellular ${CMAKE_CURRENT_SOURCE_DIR}/../../desktop/lockscreen/MangoCellular.qml)
if(NOT EXISTS ${shared_battery})
    set(shared_battery /usr/share/mangoos/lockscreen/MangoBattery.qml)
    set(shared_cellular /usr/share/mangoos/lockscreen/MangoCellular.qml)
endif()
set_source_files_properties(${shared_battery} PROPERTIES QT_RESOURCE_ALIAS qml/MangoBattery.qml)
set_source_files_properties(${shared_cellular} PROPERTIES QT_RESOURCE_ALIAS qml/MangoCellular.qml)
# MangoOS's drive icons, as Pantry shows them on the desktop.
set(shared_disk_internal ${CMAKE_CURRENT_SOURCE_DIR}/../pantry/qml/icons/disk-internal.svg)
set(shared_disk_external ${CMAKE_CURRENT_SOURCE_DIR}/../pantry/qml/icons/disk-external.svg)
set_source_files_properties(${shared_disk_internal} PROPERTIES QT_RESOURCE_ALIAS qml/icons/disk-internal.svg)
set_source_files_properties(${shared_disk_external} PROPERTIES QT_RESOURCE_ALIAS qml/icons/disk-external.svg)
set_source_files_properties(${shared_alert} PROPERTIES QT_RESOURCE_ALIAS qml/recovery/MacAlert.qml)
set_source_files_properties(${shared_caution} PROPERTIES QT_RESOURCE_ALIAS qml/recovery/caution.svg)
set_source_files_properties(${shared_logo} PROPERTIES QT_RESOURCE_ALIAS qml/icons/mangoos-logo.svg)
# The badge as one picture (the logo on its disc), made from the logo.
find_package(Python3 REQUIRED COMPONENTS Interpreter)
# --test reads the real disks with the source tree's helper (if it isn't installed).
target_compile_definitions(mangoos-setup-assistant PRIVATE
    MANGOOS_SOURCE_HELPER="${CMAKE_CURRENT_SOURCE_DIR}/system/mangoos-install-helper")
set(badge_out ${CMAKE_CURRENT_BINARY_DIR}/icons/mangoos-badge.svg)
add_custom_command(OUTPUT ${badge_out}
    COMMAND ${CMAKE_COMMAND} -E make_directory ${CMAKE_CURRENT_BINARY_DIR}/icons
    COMMAND ${Python3_EXECUTABLE} -I ${CMAKE_CURRENT_SOURCE_DIR}/tools/make-badge.py ${shared_logo} ${badge_out}
    DEPENDS tools/make-badge.py ${shared_logo} VERBATIM)
set_source_files_properties(${badge_out} PROPERTIES QT_RESOURCE_ALIAS qml/icons/mangoos-badge.svg)
qt_add_resources(mangoos-setup-assistant shared PREFIX "/" FILES ${shared_alert} ${shared_caution} ${shared_logo}
    ${shared_disk_internal} ${shared_disk_external} ${badge_out} ${shared_battery} ${shared_cellular})
# The glass shader, compiled with Qt's qsb (qt6-qtshadertools) into
# qrc:/shaders/.
find_program(QSB qsb HINTS ${QT6_INSTALL_PREFIX}/${QT6_INSTALL_LIBEXECS} ${QT6_INSTALL_PREFIX}/bin /usr/lib64/qt6/bin /usr/lib/qt6/bin REQUIRED)
set(shader_out ${CMAKE_CURRENT_BINARY_DIR}/shaders/tubeglass.frag.qsb)
add_custom_command(OUTPUT ${shader_out}
    COMMAND ${CMAKE_COMMAND} -E make_directory ${CMAKE_CURRENT_BINARY_DIR}/shaders
    COMMAND ${QSB} --qt6 -o ${shader_out} ${CMAKE_CURRENT_SOURCE_DIR}/shaders/tubeglass.frag
    DEPENDS shaders/tubeglass.frag VERBATIM)
set_source_files_properties(${shader_out} PROPERTIES QT_RESOURCE_ALIAS shaders/tubeglass.frag.qsb)
qt_add_resources(mangoos-setup-assistant shaders PREFIX "/" FILES ${shader_out})
target_link_libraries(mangoos-setup-assistant PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus)

include(GNUInstallDirs)
install(TARGETS mangoos-setup-assistant RUNTIME DESTINATION ${CMAKE_INSTALL_LIBEXECDIR})

# Its session before anyone has an account (see system/): the helper, the
# session and its user, polkit, and the boot-time check that starts it.
install(PROGRAMS system/mangoos-setup-helper system/mangoos-setup-session system/mangoos-setup-check
                 system/mangoos-install-helper
        DESTINATION ${CMAKE_INSTALL_LIBEXECDIR})
install(FILES system/mangoos-setup.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/wayland-sessions)
install(FILES system/mangoos-setup.sysusers DESTINATION lib/sysusers.d RENAME mangoos-setup.conf)
install(FILES system/mangoos-setup.tmpfiles DESTINATION lib/tmpfiles.d RENAME mangoos-setup.conf)
install(FILES system/mangoos-setup-check.service DESTINATION lib/systemd/system)
install(FILES system/org.mangoos.setup.policy DESTINATION ${CMAKE_INSTALL_DATADIR}/polkit-1/actions)
install(FILES system/50-mangoos-setup.rules DESTINATION ${CMAKE_INSTALL_DATADIR}/polkit-1/rules.d)
