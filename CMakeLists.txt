cmake_minimum_required(VERSION 3.21)
project(cleartree LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

# Full RELRO, as Arch builds its packages: every symbol is bound at start and
# the tables that hold them become read-only, so a local build is as hard.
add_link_options(-Wl,-z,relro,-z,now)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 DBus Concurrent Test QuickTest)

# Everything but main.cpp, shared by the app and the tests, so each source
# compiles once and a new file in src/ needs no line here.
file(GLOB cleartree_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM cleartree_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(cleartree_core STATIC ${cleartree_sources})
target_include_directories(cleartree_core PUBLIC src)
target_link_libraries(cleartree_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus Qt6::Concurrent)
target_compile_options(cleartree_core PUBLIC -Wall -Wextra)

add_executable(cleartree src/main.cpp src/resources.qrc)
target_link_libraries(cleartree PRIVATE cleartree_core)

# The tests load the real Main.qml, so they carry the resources too.
enable_testing()
add_executable(cleartree_tests tests/cleartree_tests.cpp src/resources.qrc)
target_link_libraries(cleartree_tests PRIVATE cleartree_core Qt6::Test Qt6::QuickTest)
add_test(NAME cleartree_tests COMMAND cleartree_tests)
set_tests_properties(cleartree_tests PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# `cmake --install build --prefix ~/.local` puts the app in the launcher
# before it is packaged; a package installs the same files under /usr.
include(GNUInstallDirs)
install(TARGETS cleartree RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/cleartree.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/cleartree.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/cleartree)
