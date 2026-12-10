cmake_minimum_required(VERSION 3.13)
project(emt VERSION 0.1.0 LANGUAGES C
        DESCRIPTION "Earth Metric Time - a decimal clock and calendar"
        HOMEPAGE_URL "https://earthmetrictime.com")

set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)
include(GNUInstallDirs)
include(CTest)

option(EMT_SANITIZE "Build tests with AddressSanitizer and UndefinedBehaviorSanitizer" OFF)
set(EMT_VECTORS "${CMAKE_CURRENT_SOURCE_DIR}/../../vectors/vectors.json" CACHE FILEPATH "Shared test vectors")
set(EMT_REFERENCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../reference" CACHE PATH "Directory of emt_ref.py")

set(EMT_SOURCES src/emt.c src/emt_adapters.c)
if(CMAKE_C_COMPILER_ID MATCHES "GNU|Clang")
  set(EMT_WARNINGS -Wall -Wextra -Werror -pedantic)
endif()

foreach(kind static shared)
  if(kind STREQUAL "static")
    add_library(emt_static STATIC ${EMT_SOURCES})
  else()
    add_library(emt_shared SHARED ${EMT_SOURCES})
    set_target_properties(emt_shared PROPERTIES VERSION ${PROJECT_VERSION} SOVERSION 0
                          WINDOWS_EXPORT_ALL_SYMBOLS ON)
  endif()
  set_target_properties(emt_${kind} PROPERTIES OUTPUT_NAME emt POSITION_INDEPENDENT_CODE ON)
  target_include_directories(emt_${kind} PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>)
  target_compile_options(emt_${kind} PRIVATE ${EMT_WARNINGS})
endforeach()
add_library(emt::emt ALIAS emt_shared)
add_library(emt::emt_static ALIAS emt_static)

set(PREFIX "${CMAKE_INSTALL_PREFIX}")
set(LIBDIR "${CMAKE_INSTALL_FULL_LIBDIR}")
set(INCLUDEDIR "${CMAKE_INSTALL_FULL_INCLUDEDIR}")
set(VERSION "${PROJECT_VERSION}")
configure_file(emt.pc.in emt.pc @ONLY)

install(TARGETS emt_static emt_shared EXPORT emtTargets
        ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
        LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
        RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES include/emt.h include/emt_adapters.h DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/emt.pc DESTINATION ${CMAKE_INSTALL_LIBDIR}/pkgconfig)
install(EXPORT emtTargets NAMESPACE emt:: DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/emt FILE emtConfig.cmake)

if(BUILD_TESTING)
  find_package(Python3 COMPONENTS Interpreter REQUIRED)
  if(EMT_SANITIZE)
    set(EMT_SAN -fsanitize=address,undefined -fno-sanitize-recover=all)
  endif()
  # The flattened vectors are regenerated from the JSON at test time; never committed.
  add_custom_command(OUTPUT vectors.txt
    COMMAND Python3::Interpreter ${CMAKE_CURRENT_SOURCE_DIR}/tests/vectors_to_txt.py
            ${EMT_VECTORS} ${EMT_REFERENCE_DIR} ${CMAKE_CURRENT_BINARY_DIR}/vectors.txt 50000
    DEPENDS ${EMT_VECTORS} tests/vectors_to_txt.py)
  add_custom_target(emt_vectors_txt ALL DEPENDS vectors.txt)
  foreach(t test_vectors test_api fuzz_parse)
    add_executable(${t} tests/${t}.c ${EMT_SOURCES})
    target_include_directories(${t} PRIVATE include)
    target_compile_options(${t} PRIVATE ${EMT_WARNINGS} ${EMT_SAN})
    target_link_options(${t} PRIVATE ${EMT_SAN})
  endforeach()
  add_dependencies(test_vectors emt_vectors_txt)
  add_test(NAME vectors COMMAND test_vectors ${CMAKE_CURRENT_BINARY_DIR}/vectors.txt)
  add_test(NAME api COMMAND test_api)
  add_test(NAME fuzz COMMAND fuzz_parse 1000000)
endif()
