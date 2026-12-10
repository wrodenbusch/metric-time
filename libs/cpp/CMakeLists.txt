cmake_minimum_required(VERSION 3.14)
project(emt
  VERSION 0.1.0
  DESCRIPTION "Earth Metric Time: one decimal clock and calendar for the whole Earth"
  HOMEPAGE_URL "https://earthmetrictime.com"
  LANGUAGES CXX)

# Header-only: consumers link emt::emt and #include <emt/emt.hpp>.
add_library(emt INTERFACE)
add_library(emt::emt ALIAS emt)
target_compile_features(emt INTERFACE cxx_std_17)
target_include_directories(emt INTERFACE
  $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
  $<INSTALL_INTERFACE:include>)

# Tests and the command-line tool are built only when this is the top-level project,
# so FetchContent / add_subdirectory consumers get just the library.
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
  set(emt_top_level ON)
else()
  set(emt_top_level OFF)
endif()
option(EMT_BUILD_TESTS "Build the emt test suite" ${emt_top_level})
option(EMT_BUILD_TOOLS "Build the emt command-line tool" ${emt_top_level})
# Packagers (vcpkg, Conan) build this as the top-level project: nothing below that could
# break their build is on by default. tests/run_all.sh turns the strict settings on.
option(EMT_INSTALL_TOOLS "Install the emt command-line tool (a header-only package normally does not)" OFF)
option(EMT_SANITIZE "Build tests with AddressSanitizer and UndefinedBehaviorSanitizer" OFF)
option(EMT_WERROR "Treat compiler warnings as errors in this project's own targets" OFF)
option(EMT_INSTALL "Generate install rules" ${emt_top_level})
set(EMT_VECTORS "${CMAKE_CURRENT_SOURCE_DIR}/../../vectors/vectors.json"
  CACHE FILEPATH "The shared test vectors (read at test time, never copied)")

# MSVC reports __cplusplus as 199711L without this; the header copes either way (it reads
# _MSVC_LANG), but consumers' own code may not.
target_compile_options(emt INTERFACE $<$<CXX_COMPILER_ID:MSVC>:/Zc:__cplusplus>)

if(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
  set(emt_base_warnings -Wall -Wextra)
  set(emt_warnings ${emt_base_warnings} -Wpedantic -Wshadow -Wconversion -Wsign-conversion)
  set(emt_werror -Werror)
elseif(MSVC)
  set(emt_base_warnings /W4 /permissive-)
  set(emt_warnings ${emt_base_warnings})
  set(emt_werror /WX)
endif()
if(EMT_WERROR)
  list(APPEND emt_base_warnings ${emt_werror})
  list(APPEND emt_warnings ${emt_werror})
endif()

if(EMT_BUILD_TOOLS)
  add_executable(emt_cli tools/emt_cli.cpp)
  set_target_properties(emt_cli PROPERTIES OUTPUT_NAME emt CXX_STANDARD 17 CXX_STANDARD_REQUIRED ON CXX_EXTENSIONS OFF)
  target_link_libraries(emt_cli PRIVATE emt::emt)
  target_compile_options(emt_cli PRIVATE ${emt_warnings})
  add_executable(emt_bench tools/bench.cpp)
  set_target_properties(emt_bench PROPERTIES CXX_STANDARD 17 CXX_STANDARD_REQUIRED ON CXX_EXTENSIONS OFF)
  target_link_libraries(emt_bench PRIVATE emt::emt)
  target_compile_options(emt_bench PRIVATE ${emt_warnings})
endif()

if(EMT_BUILD_TESTS AND NOT EXISTS "${EMT_VECTORS}")
  message(WARNING "emt: tests NOT built: the shared vectors were not found at ${EMT_VECTORS} "
    "(they live in the repository, outside libs/cpp; set EMT_VECTORS or EMT_BUILD_TESTS=OFF)")
  set(EMT_BUILD_TESTS OFF)
endif()

if(EMT_BUILD_TESTS)
  enable_testing()
  # The same suite under both language standards: C++17 is the baseline, C++20 adds
  # sys_time and std::format.
  foreach(std 17 20)
    add_executable(emt_test_cxx${std} tests/test_emt.cpp)
    set_target_properties(emt_test_cxx${std} PROPERTIES
      CXX_STANDARD ${std} CXX_STANDARD_REQUIRED ON CXX_EXTENSIONS OFF)
    target_link_libraries(emt_test_cxx${std} PRIVATE emt::emt)
    target_compile_options(emt_test_cxx${std} PRIVATE ${emt_warnings})
    target_compile_definitions(emt_test_cxx${std} PRIVATE EMT_PROJECT_VERSION="${PROJECT_VERSION}")
    if(EMT_SANITIZE AND CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
      target_compile_options(emt_test_cxx${std} PRIVATE
        -fsanitize=address,undefined -fno-sanitize-recover=undefined -fno-omit-frame-pointer)
      target_link_options(emt_test_cxx${std} PRIVATE -fsanitize=address,undefined)
    endif()
    add_test(NAME emt_cxx${std} COMMAND emt_test_cxx${std} "${EMT_VECTORS}")
  endforeach()
endif()

# Tests of the optional adapter headers (emt/date.hpp, emt/chrono_calendar.hpp,
# emt/absl.hpp, emt/boost.hpp, emt/qt.hpp). Each is built only if its library is found;
# with EMT_REQUIRE_ALL_ADAPTERS a missing library is an error instead.
option(EMT_BUILD_ADAPTER_TESTS "Build the tests of the optional adapter headers" OFF)
option(EMT_REQUIRE_ALL_ADAPTERS "Fail if any adapter's library is missing" OFF)
if(EMT_BUILD_ADAPTER_TESTS)
  enable_testing()
  function(emt_adapter_test name std)
    add_executable(emt_adapter_${name} tests/adapters/test_${name}.cpp)
    set_target_properties(emt_adapter_${name} PROPERTIES
      CXX_STANDARD ${std} CXX_STANDARD_REQUIRED ON CXX_EXTENSIONS OFF)
    target_link_libraries(emt_adapter_${name} PRIVATE emt::emt ${ARGN})
    # The adapters' own headers are not held to -Wconversion; emt's are, through the main tests.
    target_compile_options(emt_adapter_${name} PRIVATE ${emt_base_warnings})
    if(EMT_SANITIZE AND CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
      target_compile_options(emt_adapter_${name} PRIVATE -fsanitize=undefined -fno-sanitize-recover=undefined)
      target_link_options(emt_adapter_${name} PRIVATE -fsanitize=undefined)
    endif()
    add_test(NAME emt_adapter_${name} COMMAND emt_adapter_${name} "${EMT_VECTORS}")
  endfunction()
  set(emt_missing "")

  emt_adapter_test(chrono_calendar 20)

  find_package(date CONFIG QUIET)
  if(date_FOUND)
    emt_adapter_test(date 17 date::date)
  else()
    list(APPEND emt_missing "date (Howard Hinnant)")
  endif()

  find_package(absl CONFIG QUIET)
  if(absl_FOUND)
    emt_adapter_test(absl 17 absl::time)
  else()
    list(APPEND emt_missing "Abseil")
  endif()

  find_package(Boost CONFIG QUIET COMPONENTS date_time)
  if(Boost_FOUND)
    emt_adapter_test(boost 17 Boost::date_time)
  else()
    list(APPEND emt_missing "Boost.DateTime")
  endif()

  find_package(Qt6 CONFIG QUIET COMPONENTS Core)
  if(Qt6_FOUND)
    emt_adapter_test(qt 17 Qt6::Core)
  else()
    list(APPEND emt_missing "Qt 6")
  endif()

  if(emt_missing)
    if(EMT_REQUIRE_ALL_ADAPTERS)
      message(FATAL_ERROR "Adapter libraries not found: ${emt_missing}")
    endif()
    message(STATUS "emt: adapter tests NOT built for: ${emt_missing}")
  endif()
endif()

if(EMT_INSTALL)
  include(GNUInstallDirs)
  include(CMakePackageConfigHelpers)
  install(DIRECTORY include/ DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
  install(TARGETS emt EXPORT emtTargets)
  install(EXPORT emtTargets NAMESPACE emt:: DESTINATION ${CMAKE_INSTALL_DATADIR}/cmake/emt)
  configure_package_config_file(cmake/emtConfig.cmake.in "${CMAKE_CURRENT_BINARY_DIR}/emtConfig.cmake"
    INSTALL_DESTINATION ${CMAKE_INSTALL_DATADIR}/cmake/emt)
  write_basic_package_version_file("${CMAKE_CURRENT_BINARY_DIR}/emtConfigVersion.cmake"
    COMPATIBILITY SameMinorVersion ARCH_INDEPENDENT)  # 0.x: a minor release may change the API
  install(FILES "${CMAKE_CURRENT_BINARY_DIR}/emtConfig.cmake" "${CMAKE_CURRENT_BINARY_DIR}/emtConfigVersion.cmake"
    DESTINATION ${CMAKE_INSTALL_DATADIR}/cmake/emt)
  install(FILES LICENSE-MIT LICENSE-APACHE DESTINATION ${CMAKE_INSTALL_DATADIR}/doc/emt)
  if(EMT_BUILD_TOOLS AND EMT_INSTALL_TOOLS)
    install(TARGETS emt_cli RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
  endif()
endif()
