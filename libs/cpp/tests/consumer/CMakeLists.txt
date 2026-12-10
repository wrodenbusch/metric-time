# A minimal downstream project, used by tests/run_all.sh to prove that the package can
# be consumed in each supported way. Select with -DEMT_CONSUME=find_package|fetchcontent|subdirectory.
cmake_minimum_required(VERSION 3.14)
project(emt_consumer LANGUAGES CXX)

set(EMT_CONSUME "find_package" CACHE STRING "How to obtain emt")
set(EMT_SOURCE "${CMAKE_CURRENT_SOURCE_DIR}/../.." CACHE PATH "The emt source tree (for fetchcontent/subdirectory)")

if(EMT_CONSUME STREQUAL "find_package")
  find_package(emt 0.1 REQUIRED CONFIG)
elseif(EMT_CONSUME STREQUAL "fetchcontent")
  include(FetchContent)
  # A real project would give GIT_REPOSITORY and GIT_TAG; the test uses the local tree.
  FetchContent_Declare(emt SOURCE_DIR "${EMT_SOURCE}")
  FetchContent_MakeAvailable(emt)
else()
  add_subdirectory("${EMT_SOURCE}" emt)
endif()

add_executable(consumer main.cpp)
target_link_libraries(consumer PRIVATE emt::emt)
enable_testing()
add_test(NAME consumer COMMAND consumer)
