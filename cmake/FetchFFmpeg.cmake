# Builds the part of FFmpeg this plugin needs (libavcodec + libavutil, only
# the codecs listed below) as static libraries, from a pinned, checksummed
# FFmpeg release. They are linked into the plugins, so a plugin is one file
# with no FFmpeg DLLs next to it, and a new FFmpeg version only comes in by
# changing the version here.
#
# Runs once at configure time (about 2-3 minutes) and again only when
# something in this file or build_ffmpeg.sh changes. LGPL configuration: no
# --enable-gpl / --enable-nonfree, no external libraries.
#
# Windows: compiled with MSVC, static CRT like the rest of the build. FFmpeg's
# build needs a POSIX shell, make and nasm: the shell is the one that comes
# with Git for Windows, make and nasm are downloaded into the build tree.
# Linux: needs make, nasm and gcc from the system.
include(FetchContent)

set(MXFSRC_FFMPEG_VERSION 9.1)
set(_mxfsrc_ffmpeg_sha256 1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433)

# Decoders: everything ToAvCodecId() in src/codec/avcodec_decoder.cpp maps to.
set(_mxfsrc_ffmpeg_decoders h264,mpeg2video,mpeg4,dvvideo,jpeg2000,dnxhd,prores,ffv1)
# Encoders: only used by the tests, to produce essence to decode.
set(_mxfsrc_ffmpeg_encoders mpeg2video,dnxhd,prores_ks,jpeg2000)

set(_mxfsrc_ffmpeg_options
  --disable-everything --disable-autodetect --disable-programs --disable-doc
  --disable-network --disable-avdevice --disable-avformat --disable-avfilter
  --disable-swscale --disable-swresample --disable-debug
  --enable-static --disable-shared
  --enable-decoder=${_mxfsrc_ffmpeg_decoders}
  --enable-encoder=${_mxfsrc_ffmpeg_encoders})
if(MSVC)
  list(APPEND _mxfsrc_ffmpeg_options --toolchain=msvc --extra-cflags=-MT)
else()
  list(APPEND _mxfsrc_ffmpeg_options --enable-pic)
endif()

FetchContent_Declare(ffmpeg_source
  URL "https://ffmpeg.org/releases/ffmpeg-${MXFSRC_FFMPEG_VERSION}.tar.xz"
  URL_HASH SHA256=${_mxfsrc_ffmpeg_sha256}
  DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
FetchContent_MakeAvailable(ffmpeg_source)

set(_mxfsrc_ffmpeg_tool_dirs "")
if(WIN32)
  FetchContent_Declare(nasm_prebuilt
    URL "https://www.nasm.us/pub/nasm/releasebuilds/3.02/win64/nasm-3.02-win64.zip"
    URL_HASH SHA256=161d0bfaff53c2f9e9f3e69fd0672323ebabafd1268976a5cec11be92a19aee7
    DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
  FetchContent_Declare(make_prebuilt
    URL "https://repo.msys2.org/msys/x86_64/make-4.4.1-3-x86_64.pkg.tar.zst"
    URL_HASH SHA256=af0bdba17f06fe037f0194069adaa31a8fe45f1a11381501896aea1fae37bd5d
    DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
  FetchContent_MakeAvailable(nasm_prebuilt make_prebuilt)
  find_program(MXFSRC_NASM nasm PATHS "${nasm_prebuilt_SOURCE_DIR}" NO_DEFAULT_PATH REQUIRED)
  find_program(MXFSRC_MAKE make PATHS "${make_prebuilt_SOURCE_DIR}" PATH_SUFFIXES usr/bin bin
    NO_DEFAULT_PATH REQUIRED)
  # Not simply "bash" from PATH: that may be WSL's.
  find_package(Git REQUIRED)
  get_filename_component(_mxfsrc_git_dir "${GIT_EXECUTABLE}" DIRECTORY)
  find_program(MXFSRC_BASH bash
    PATHS "${_mxfsrc_git_dir}/../bin" "${_mxfsrc_git_dir}/../../bin" "$ENV{ProgramFiles}/Git/bin"
    NO_DEFAULT_PATH REQUIRED)
else()
  find_program(MXFSRC_NASM nasm REQUIRED)
  find_program(MXFSRC_MAKE make REQUIRED)
  find_program(MXFSRC_BASH bash REQUIRED)
endif()
foreach(_tool "${MXFSRC_NASM}" "${MXFSRC_MAKE}")
  get_filename_component(_dir "${_tool}" DIRECTORY)
  list(APPEND _mxfsrc_ffmpeg_tool_dirs "${_dir}")
endforeach()

set(FFMPEG_ROOT "${CMAKE_BINARY_DIR}/_deps/ffmpeg-static")
set(_mxfsrc_avcodec_lib "${FFMPEG_ROOT}/lib/${CMAKE_STATIC_LIBRARY_PREFIX}avcodec${CMAKE_STATIC_LIBRARY_SUFFIX}")
set(_mxfsrc_avutil_lib "${FFMPEG_ROOT}/lib/${CMAKE_STATIC_LIBRARY_PREFIX}avutil${CMAKE_STATIC_LIBRARY_SUFFIX}")

file(SHA256 "${CMAKE_CURRENT_LIST_DIR}/build_ffmpeg.sh" _mxfsrc_script_hash)
set(_mxfsrc_ffmpeg_id "${_mxfsrc_ffmpeg_sha256} ${_mxfsrc_ffmpeg_options} ${_mxfsrc_script_hash}")
set(_mxfsrc_ffmpeg_stamp "${FFMPEG_ROOT}/built.txt")
set(_mxfsrc_ffmpeg_built "")
if(EXISTS "${_mxfsrc_ffmpeg_stamp}" AND EXISTS "${_mxfsrc_avcodec_lib}" AND EXISTS "${_mxfsrc_avutil_lib}")
  file(READ "${_mxfsrc_ffmpeg_stamp}" _mxfsrc_ffmpeg_built)
endif()

if(NOT _mxfsrc_ffmpeg_built STREQUAL _mxfsrc_ffmpeg_id)
  set(_mxfsrc_ffmpeg_log "${CMAKE_BINARY_DIR}/_deps/ffmpeg-static-build.log")
  message(STATUS "Building static FFmpeg ${MXFSRC_FFMPEG_VERSION} (takes a few minutes, log: ${_mxfsrc_ffmpeg_log})")
  file(REMOVE_RECURSE "${FFMPEG_ROOT}")
  cmake_host_system_information(RESULT _mxfsrc_jobs QUERY NUMBER_OF_LOGICAL_CORES)
  set(_mxfsrc_ffmpeg_command "${MXFSRC_BASH}" "${CMAKE_CURRENT_LIST_DIR}/build_ffmpeg.sh"
    "${ffmpeg_source_SOURCE_DIR}" "${CMAKE_BINARY_DIR}/_deps/ffmpeg-static-build" "${FFMPEG_ROOT}"
    "${_mxfsrc_jobs}" ${_mxfsrc_ffmpeg_tool_dirs} -- ${_mxfsrc_ffmpeg_options})
  if(MSVC AND NOT DEFINED ENV{INCLUDE})
    # Visual Studio generator: no compiler environment here yet, set it up.
    set(_mxfsrc_vcvars "${CMAKE_GENERATOR_INSTANCE}/VC/Auxiliary/Build/vcvarsall.bat")
    if(NOT EXISTS "${_mxfsrc_vcvars}")
      message(FATAL_ERROR "vcvarsall.bat not found; run CMake from a Visual Studio x64 command prompt")
    endif()
    file(TO_NATIVE_PATH "${_mxfsrc_vcvars}" _mxfsrc_vcvars)
    set(_mxfsrc_bat "@call \"${_mxfsrc_vcvars}\" x64\n@if errorlevel 1 exit /b 1\n@")
    foreach(_arg IN LISTS _mxfsrc_ffmpeg_command)
      string(APPEND _mxfsrc_bat "\"${_arg}\" ")
    endforeach()
    set(_mxfsrc_bat_file "${CMAKE_BINARY_DIR}/_deps/ffmpeg-static-build.bat")
    file(WRITE "${_mxfsrc_bat_file}" "${_mxfsrc_bat}\n")
    file(TO_NATIVE_PATH "${_mxfsrc_bat_file}" _mxfsrc_bat_file)
    set(_mxfsrc_ffmpeg_command cmd /c "${_mxfsrc_bat_file}")
  endif()
  execute_process(COMMAND ${_mxfsrc_ffmpeg_command}
    OUTPUT_FILE "${_mxfsrc_ffmpeg_log}" ERROR_FILE "${_mxfsrc_ffmpeg_log}"
    RESULT_VARIABLE _mxfsrc_result)
  if(NOT _mxfsrc_result EQUAL 0 OR NOT EXISTS "${_mxfsrc_avcodec_lib}" OR NOT EXISTS "${_mxfsrc_avutil_lib}")
    file(STRINGS "${_mxfsrc_ffmpeg_log}" _mxfsrc_log_lines)
    list(LENGTH _mxfsrc_log_lines _mxfsrc_log_count)
    if(_mxfsrc_log_count GREATER 40)
      math(EXPR _mxfsrc_log_start "${_mxfsrc_log_count} - 40")
      list(SUBLIST _mxfsrc_log_lines ${_mxfsrc_log_start} 40 _mxfsrc_log_lines)
    endif()
    list(JOIN _mxfsrc_log_lines "\n" _mxfsrc_log_tail)
    message(FATAL_ERROR "Building FFmpeg failed (${_mxfsrc_result}); end of ${_mxfsrc_ffmpeg_log}:\n${_mxfsrc_log_tail}")
  endif()
  # Shipped with the packages: licence, and what the LGPL asks us to state.
  file(COPY_FILE "${ffmpeg_source_SOURCE_DIR}/COPYING.LGPLv2.1" "${FFMPEG_ROOT}/LICENSE.txt")
  list(JOIN _mxfsrc_ffmpeg_options " " _mxfsrc_options_text)
  file(WRITE "${FFMPEG_ROOT}/BUILDINFO.txt"
    "FFmpeg ${MXFSRC_FFMPEG_VERSION}, unmodified, statically linked (LGPL 2.1 or later)\n"
    "Source: https://ffmpeg.org/releases/ffmpeg-${MXFSRC_FFMPEG_VERSION}.tar.xz\n"
    "SHA256: ${_mxfsrc_ffmpeg_sha256}\n"
    "Configured with: ${_mxfsrc_options_text}\n")
  file(WRITE "${_mxfsrc_ffmpeg_stamp}" "${_mxfsrc_ffmpeg_id}")
endif()

add_library(FFmpeg_avutil STATIC IMPORTED GLOBAL)
add_library(FFmpeg_avcodec STATIC IMPORTED GLOBAL)
set_target_properties(FFmpeg_avutil PROPERTIES IMPORTED_LOCATION "${_mxfsrc_avutil_lib}")
set_target_properties(FFmpeg_avcodec PROPERTIES IMPORTED_LOCATION "${_mxfsrc_avcodec_lib}")
set_target_properties(FFmpeg_avutil FFmpeg_avcodec PROPERTIES
  INTERFACE_INCLUDE_DIRECTORIES "${FFMPEG_ROOT}/include")
target_link_libraries(FFmpeg_avcodec INTERFACE FFmpeg_avutil)
if(WIN32)
  target_link_libraries(FFmpeg_avutil INTERFACE bcrypt user32 ole32)
  # FFmpeg is always built against the release CRT.
  target_link_options(FFmpeg_avutil INTERFACE "$<$<CONFIG:Debug>:/NODEFAULTLIB:libcmt>")
else()
  target_link_libraries(FFmpeg_avutil INTERFACE m pthread)
endif()

# Link settings for a plugin that carries FFmpeg, curl (and on Linux OpenSSL)
# inside itself, and the test that it depends on nothing but the system.
function(mxfsrc_single_file_plugin target)
  if(NOT WIN32)
    # -Bsymbolic: FFmpeg's assembly needs its symbols bound inside the plugin.
    # --exclude-libs: don't export the libraries' symbols, so they can't mix
    # with another FFmpeg or OpenSSL in the same host process.
    target_link_options(${target} PRIVATE -Wl,-Bsymbolic -Wl,--exclude-libs,ALL -Wl,--no-undefined)
  endif()
  if(BUILD_TESTS)
    add_test(NAME ${target}_single_file COMMAND "${CMAKE_COMMAND}"
      "-DPLUGIN=$<TARGET_FILE:${target}>" "-DLINKER=${CMAKE_LINKER}"
      -P "${CMAKE_SOURCE_DIR}/cmake/CheckSingleFile.cmake")
  endif()
endfunction()
