cmake_minimum_required(VERSION 3.16)

# FixMotd — MetaMod:Source 2 plugin (CS2)
# Output: build/addons/FixMotd/FixMotd.so

project(FixMotd LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(FIXMOTD_OPTIMIZE "Enable -O3 in Release" ON)

function(fixmotd_try_path OUT_VAR)
  set(${OUT_VAR} "" PARENT_SCOPE)
  foreach(candidate IN LISTS ARGN)
    if(candidate AND EXISTS "${candidate}")
      set(${OUT_VAR} "${candidate}" PARENT_SCOPE)
      return()
    endif()
  endforeach()
endfunction()

if(NOT HL2SDK_PATH AND DEFINED ENV{HL2SDKCS2})
  set(HL2SDK_PATH "$ENV{HL2SDKCS2}")
endif()
if(NOT MMS_PATH AND DEFINED ENV{MMSOURCE112})
  set(MMS_PATH "$ENV{MMSOURCE112}")
elseif(NOT MMS_PATH AND DEFINED ENV{MMSOURCE_DEV})
  set(MMS_PATH "$ENV{MMSOURCE_DEV}")
endif()

set(_fixmotd_roots
  "${CMAKE_SOURCE_DIR}"
  "${CMAKE_SOURCE_DIR}/.."
  "${CMAKE_SOURCE_DIR}/../.."
)
foreach(_root IN LISTS _fixmotd_roots)
  list(APPEND _fixmotd_hl2sdk_candidates "${_root}/deps/s2sdk-cs2")
  list(APPEND _fixmotd_mms_candidates "${_root}/deps/metamod-source")
endforeach()

if(NOT HL2SDK_PATH OR NOT EXISTS "${HL2SDK_PATH}/public/tier0/dbg.h")
  fixmotd_try_path(_found_hl2sdk ${_fixmotd_hl2sdk_candidates})
  if(_found_hl2sdk)
    set(HL2SDK_PATH "${_found_hl2sdk}")
  endif()
endif()
if(NOT MMS_PATH OR NOT EXISTS "${MMS_PATH}/core/ISmmPlugin.h")
  fixmotd_try_path(_found_mms ${_fixmotd_mms_candidates})
  if(_found_mms)
    set(MMS_PATH "${_found_mms}")
  endif()
endif()

set(HL2SDK_PATH "${HL2SDK_PATH}" CACHE PATH "Path to s2sdk-cs2")
set(MMS_PATH "${MMS_PATH}" CACHE PATH "Path to metamod-source")

if(NOT HL2SDK_PATH OR NOT EXISTS "${HL2SDK_PATH}/public/tier0/dbg.h")
  message(FATAL_ERROR "s2sdk not found. Run: bash build_cmake.sh")
endif()
if(NOT MMS_PATH OR NOT EXISTS "${MMS_PATH}/core/ISmmPlugin.h")
  message(FATAL_ERROR "Metamod:Source not found. Run: bash build_cmake.sh")
endif()

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()

set(MMS_CORE "${MMS_PATH}/core")
include("${CMAKE_CURRENT_SOURCE_DIR}/../deps/s2sdk.cmake")

add_library(fixmotd_flags INTERFACE)

target_compile_definitions(fixmotd_flags INTERFACE
  META_IS_SOURCE2
  SOURCE_ENGINE=25
  SE_CS2=25
  GAME_DLL
  RAD_TELEMETRY_DISABLED
  stricmp=strcasecmp
  _stricmp=strcasecmp
  _snprintf=snprintf
  _vsnprintf=vsnprintf
  HAVE_STDINT_H
  GNUC
)

if(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
  target_compile_options(fixmotd_flags INTERFACE
    -pipe
    -fno-strict-aliasing
    -Wall
    -Wno-uninitialized
    -Wno-parentheses
    -Wno-unused
    -Wno-switch
    -Wno-sign-compare
    -Wno-attributes
    -Wno-invalid-offsetof
    -Wno-non-virtual-dtor
    -Wno-overloaded-virtual
    -fno-threadsafe-statics
    -fvisibility=hidden
    -fvisibility-inlines-hidden
    -fno-omit-frame-pointer
    $<$<COMPILE_LANGUAGE:CXX>:-std=c++17>
  )
endif()

if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  target_compile_definitions(fixmotd_flags INTERFACE
    LINUX
    _LINUX
    POSIX
    _FILE_OFFSET_BITS=64
    X64BITS
    PLATFORM_64BITS
    COMPILER_GCC
    _GLIBCXX_USE_CXX11_ABI=0
  )
  target_compile_options(fixmotd_flags INTERFACE -fPIC -msse)
  if(CMAKE_BUILD_TYPE STREQUAL "Release" AND FIXMOTD_OPTIMIZE)
    target_compile_options(fixmotd_flags INTERFACE -O3)
    target_compile_definitions(fixmotd_flags INTERFACE NDEBUG)
  endif()
endif()

target_include_directories(fixmotd_flags INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}"
  "${MMS_CORE}"
  "${MMS_PATH}/third_party/khook/include"
  ${S2SDK_INCLUDE_DIRS}
)

set(FIXMOTD_PROTO_FILES
  "${HL2SDK_PATH}/common/valveextensions.proto"
  "${HL2SDK_PATH}/common/network_connection.proto"
  "${HL2SDK_PATH}/common/networkbasetypes.proto"
)

if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  set(FIXMOTD_PROTOC "${S2SDK_PROTOC_LINUX}")
else()
  set(FIXMOTD_PROTOC "${S2SDK_PROTOC_WIN}")
endif()

if(NOT EXISTS "${FIXMOTD_PROTOC}")
  message(FATAL_ERROR "protoc not found: ${FIXMOTD_PROTOC}")
endif()

set(FIXMOTD_PROTO_GEN_DIR "${CMAKE_CURRENT_BINARY_DIR}/generated")
file(MAKE_DIRECTORY "${FIXMOTD_PROTO_GEN_DIR}")

set(FIXMOTD_PROTO_SRCS "")
set(FIXMOTD_PROTO_HDRS "")

foreach(proto ${FIXMOTD_PROTO_FILES})
  get_filename_component(proto_name "${proto}" NAME_WE)
  set(out_cc "${FIXMOTD_PROTO_GEN_DIR}/${proto_name}.pb.cc")
  set(out_h "${FIXMOTD_PROTO_GEN_DIR}/${proto_name}.pb.h")
  list(APPEND FIXMOTD_PROTO_SRCS "${out_cc}")
  list(APPEND FIXMOTD_PROTO_HDRS "${out_h}")

  add_custom_command(
    OUTPUT "${out_cc}" "${out_h}"
    COMMAND "${FIXMOTD_PROTOC}"
      --cpp_out=${FIXMOTD_PROTO_GEN_DIR}
      "-I${HL2SDK_PATH}/common"
      "-I${HL2SDK_PATH}/thirdparty/protobuf-3.21.8/src"
      "${proto}"
    DEPENDS "${proto}"
    COMMENT "Generating ${proto_name}.pb.cc"
    VERBATIM
  )
endforeach()

add_custom_target(fixmotd_protoc DEPENDS ${FIXMOTD_PROTO_SRCS} ${FIXMOTD_PROTO_HDRS})

set(FIXMOTD_PLUGIN_SRCS
  FixMotd.cpp
  tier0_stubs.cpp
)

set(FIXMOTD_SDK_SRCS
  "${S2SDK_MEMOVERRIDE}"
  "${S2SDK_CONVAR_CPP}"
)

add_library(FixMotd SHARED
  ${FIXMOTD_PLUGIN_SRCS}
  ${FIXMOTD_SDK_SRCS}
  ${FIXMOTD_PROTO_SRCS}
)

add_dependencies(FixMotd fixmotd_protoc)

target_link_libraries(FixMotd PRIVATE fixmotd_flags)
target_include_directories(FixMotd PRIVATE "${FIXMOTD_PROTO_GEN_DIR}")

set_target_properties(FixMotd PROPERTIES
  PREFIX ""
  OUTPUT_NAME "FixMotd"
)

if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  set(HL2SDK_LIB "${S2SDK_LIBDIR}")
  set(FIXMOTD_SDK_LIBS
    "${HL2SDK_LIB}/mathlib.a"
    "${HL2SDK_LIB}/interfaces.a"
    "${HL2SDK_LIB}/release/libprotobuf.a"
  )
  foreach(lib ${FIXMOTD_SDK_LIBS})
    if(NOT EXISTS "${lib}")
      message(FATAL_ERROR "Missing HL2SDK library: ${lib}")
    endif()
  endforeach()

  target_link_libraries(FixMotd PRIVATE
    ${FIXMOTD_SDK_LIBS}
    dl
    pthread
    m
  )

  target_link_options(FixMotd PRIVATE
    -static-libgcc
    -static-libstdc++
  )

  set(FIXMOTD_OUT_DIR "${CMAKE_BINARY_DIR}/addons/FixMotd")
  set_target_properties(FixMotd PROPERTIES
    LIBRARY_OUTPUT_DIRECTORY "${FIXMOTD_OUT_DIR}"
  )

  set(FIXMOTD_PKG_METAMOD "${CMAKE_BINARY_DIR}/addons/metamod")
  add_custom_target(fixmotd_package ALL
    DEPENDS FixMotd
    COMMAND ${CMAKE_COMMAND} -E make_directory "${FIXMOTD_PKG_METAMOD}"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
      "${CMAKE_SOURCE_DIR}/FixMotd.vdf" "${FIXMOTD_PKG_METAMOD}/"
    COMMENT "Packaging addons/FixMotd layout"
  )
else()
  message(FATAL_ERROR "Unsupported platform: ${CMAKE_SYSTEM_NAME} (use WSL/Linux build_cmake.sh)")
endif()

message(STATUS "FixMotd: S2SDK=${HL2SDK_PATH}")
message(STATUS "FixMotd: MMS=${MMS_PATH}")
