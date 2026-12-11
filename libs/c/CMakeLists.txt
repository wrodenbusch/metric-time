# SPDX-License-Identifier: MIT OR Apache-2.0
cmake_minimum_required(VERSION 3.13)
project(emt VERSION 0.1.0 LANGUAGES C
        DESCRIPTION "Earth Metric Time - a decimal clock and calendar"
        HOMEPAGE_URL "https://earthmetrictime.org")

set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)
include(GNUInstallDirs)
include(CMakePackageConfigHelpers)

# Top-level project?  (PROJECT_IS_TOP_LEVEL needs CMake 3.21.)
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
  set(EMT_TOP_LEVEL ON)
else()
  set(EMT_TOP_LEVEL OFF)
endif()

# One library, static or shared as BUILD_SHARED_LIBS says (the vcpkg/Conan convention).
option(BUILD_SHARED_LIBS "Build libemt as a shared library" OFF)
# Tests are on only when this is the top-level project, so add_subdirectory/FetchContent
# users never need Python or the monorepo's vectors/ and reference/ directories.
option(EMT_BUILD_TESTS "Build and register the tests" ${EMT_TOP_LEVEL})
# -Werror is for CI and development, never for a packager's build of the library.
option(EMT_WERROR "Treat compiler warnings as errors when building the library" OFF)
option(EMT_SANITIZE "Build tests with AddressSanitizer and UndefinedBehaviorSanitizer" OFF)
set(EMT_VECTORS "${CMAKE_CURRENT_SOURCE_DIR}/../../vectors/vectors.json" CACHE FILEPATH "Shared test vectors")
set(EMT_REFERENCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../reference" CACHE PATH "Directory of emt_ref.py")

set(EMT_SOURCES src/emt.c src/emt_adapters.c)
set(EMT_WARNINGS "")
if(CMAKE_C_COMPILER_ID MATCHES "GNU|Clang")
  set(EMT_WARNINGS -Wall -Wextra -pedantic)
  if(EMT_WERROR)
    list(APPEND EMT_WARNINGS -Werror)
  endif()
endif()

add_library(emt ${EMT_SOURCES})
add_library(emt::emt ALIAS emt)
# 0.x: every minor release may break the ABI, so the SONAME carries major.minor (libemt.so.0.1).
set_target_properties(emt PROPERTIES
  VERSION ${PROJECT_VERSION}
  SOVERSION ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
  POSITION_INDEPENDENT_CODE ON
  WINDOWS_EXPORT_ALL_SYMBOLS ON)
target_include_directories(emt PUBLIC
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
  $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>)
target_compile_options(emt PRIVATE ${EMT_WARNINGS})

# pkg-config file: libdir/includedir relative to ${prefix} when they are relative paths.
set(PREFIX "${CMAKE_INSTALL_PREFIX}")
if(IS_ABSOLUTE "${CMAKE_INSTALL_LIBDIR}")
  set(LIBDIR "${CMAKE_INSTALL_LIBDIR}")
else()
  set(LIBDIR "\${prefix}/${CMAKE_INSTALL_LIBDIR}")
endif()
if(IS_ABSOLUTE "${CMAKE_INSTALL_INCLUDEDIR}")
  set(INCLUDEDIR "${CMAKE_INSTALL_INCLUDEDIR}")
else()
  set(INCLUDEDIR "\${prefix}/${CMAKE_INSTALL_INCLUDEDIR}")
endif()
set(VERSION "${PROJECT_VERSION}")
configure_file(emt.pc.in emt.pc @ONLY)

# find_package(emt 0.1 REQUIRED) then target_link_libraries(app emt::emt).
set(EMT_CMAKE_DIR ${CMAKE_INSTALL_LIBDIR}/cmake/emt)
file(WRITE ${CMAKE_CURRENT_BINARY_DIR}/emtConfig.cmake
  "# SPDX-License-Identifier: MIT OR Apache-2.0\ninclude(\"\${CMAKE_CURRENT_LIST_DIR}/emtTargets.cmake\")\n")
# 0.x: only the same minor version is compatible.
write_basic_package_version_file(${CMAKE_CURRENT_BINARY_DIR}/emtConfigVersion.cmake
  VERSION ${PROJECT_VERSION} COMPATIBILITY SameMinorVersion)

install(TARGETS emt EXPORT emtTargets
        ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
        LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
        RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES include/emt.h include/emt_adapters.h DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/emt.pc DESTINATION ${CMAKE_INSTALL_LIBDIR}/pkgconfig)
install(EXPORT emtTargets NAMESPACE emt:: DESTINATION ${EMT_CMAKE_DIR} FILE emtTargets.cmake)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/emtConfig.cmake ${CMAKE_CURRENT_BINARY_DIR}/emtConfigVersion.cmake
        DESTINATION ${EMT_CMAKE_DIR})
install(FILES LICENSE-MIT LICENSE-APACHE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/emt)

if(EMT_BUILD_TESTS)
  enable_testing()
  if(EMT_SANITIZE)
    set(EMT_SAN -fsanitize=address,undefined -fno-sanitize-recover=all)
  endif()
  # The tests compile the sources directly, with -Werror on gcc/clang.
  set(EMT_TEST_WARNINGS "")
  if(CMAKE_C_COMPILER_ID MATCHES "GNU|Clang")
    set(EMT_TEST_WARNINGS -Wall -Wextra -pedantic -Werror)
  endif()
  foreach(t test_api fuzz_parse fuzz_target)
    add_executable(${t} tests/${t}.c ${EMT_SOURCES})
    target_include_directories(${t} PRIVATE include)
    target_compile_options(${t} PRIVATE ${EMT_TEST_WARNINGS} ${EMT_SAN})
    target_link_options(${t} PRIVATE ${EMT_SAN})
  endforeach()
  add_test(NAME api COMMAND test_api)
  add_test(NAME fuzz COMMAND fuzz_parse 1000000)
  add_test(NAME fuzz_formats COMMAND fuzz_target 1000000)

  # The shared vectors need the monorepo's vectors/ and reference/, and Python 3.
  find_package(Python3 COMPONENTS Interpreter)
  if(EXISTS "${EMT_VECTORS}" AND EXISTS "${EMT_REFERENCE_DIR}/emt_ref.py" AND Python3_Interpreter_FOUND)
    # The flattened vectors are regenerated from the JSON at build time; never committed.
    add_custom_command(OUTPUT vectors.txt
      COMMAND Python3::Interpreter ${CMAKE_CURRENT_SOURCE_DIR}/tests/vectors_to_txt.py
              ${EMT_VECTORS} ${EMT_REFERENCE_DIR} ${CMAKE_CURRENT_BINARY_DIR}/vectors.txt 50000
      DEPENDS ${EMT_VECTORS} tests/vectors_to_txt.py ${EMT_REFERENCE_DIR}/emt_ref.py)
    add_custom_target(emt_vectors_txt ALL DEPENDS vectors.txt)
    add_executable(test_vectors tests/test_vectors.c ${EMT_SOURCES})
    target_include_directories(test_vectors PRIVATE include)
    target_compile_options(test_vectors PRIVATE ${EMT_TEST_WARNINGS} ${EMT_SAN})
    target_link_options(test_vectors PRIVATE ${EMT_SAN})
    add_dependencies(test_vectors emt_vectors_txt)
    add_test(NAME vectors COMMAND test_vectors ${CMAKE_CURRENT_BINARY_DIR}/vectors.txt)
  else()
    message(WARNING "emt: the shared vector test is SKIPPED (it needs ${EMT_VECTORS}, "
                    "${EMT_REFERENCE_DIR}/emt_ref.py and Python 3); the api and fuzz tests still run")
  endif()
endif()
