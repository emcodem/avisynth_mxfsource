# Linux only (Windows uses Schannel): builds OpenSSL's libssl/libcrypto as
# static libraries for curl, so the plugins don't depend on the system's
# OpenSSL version. Distributions' own libcrypto.a is no option: it is built
# with zstd and jitterentropy, which would have to come along.
#
# OpenSSL security fixes come in by raising the version here (3.5 is the
# long-term support series). Runs once at configure time, needs perl and make.
include(FetchContent)

set(MXFSRC_OPENSSL_VERSION 3.5.10)
set(_mxfsrc_openssl_sha256 809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03)
# no-autoload-config: the host system's openssl.cnf is written for its own
# OpenSSL, not for this one.
set(_mxfsrc_openssl_options no-shared no-module no-dso no-engine no-legacy no-zlib no-comp
  no-apps no-docs no-tests no-autoload-config --openssldir=/etc/ssl --libdir=lib)

FetchContent_Declare(openssl_source
  URL "https://github.com/openssl/openssl/releases/download/openssl-${MXFSRC_OPENSSL_VERSION}/openssl-${MXFSRC_OPENSSL_VERSION}.tar.gz"
  URL_HASH SHA256=${_mxfsrc_openssl_sha256}
  DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
FetchContent_MakeAvailable(openssl_source)

set(_mxfsrc_openssl_root "${CMAKE_BINARY_DIR}/_deps/openssl-static")
set(_mxfsrc_openssl_stamp "${_mxfsrc_openssl_root}/built.txt")
set(_mxfsrc_openssl_id "${_mxfsrc_openssl_sha256} ${_mxfsrc_openssl_options}")
set(_mxfsrc_openssl_built "")
if(EXISTS "${_mxfsrc_openssl_stamp}")
  file(READ "${_mxfsrc_openssl_stamp}" _mxfsrc_openssl_built)
endif()

if(NOT _mxfsrc_openssl_built STREQUAL _mxfsrc_openssl_id)
  find_program(MXFSRC_PERL perl REQUIRED)
  find_program(MXFSRC_MAKE make REQUIRED)
  set(_mxfsrc_openssl_build "${CMAKE_BINARY_DIR}/_deps/openssl-static-build")
  set(_mxfsrc_openssl_log "${CMAKE_BINARY_DIR}/_deps/openssl-static-build.log")
  message(STATUS "Building static OpenSSL ${MXFSRC_OPENSSL_VERSION} (takes a minute or two, log: ${_mxfsrc_openssl_log})")
  file(REMOVE_RECURSE "${_mxfsrc_openssl_root}" "${_mxfsrc_openssl_build}")
  file(MAKE_DIRECTORY "${_mxfsrc_openssl_build}")
  cmake_host_system_information(RESULT _mxfsrc_jobs QUERY NUMBER_OF_LOGICAL_CORES)
  file(REMOVE "${_mxfsrc_openssl_log}")
  foreach(_step configure build install)
    if(_step STREQUAL configure)
      set(_command "${MXFSRC_PERL}" "${openssl_source_SOURCE_DIR}/Configure"
        "--prefix=${_mxfsrc_openssl_root}" ${_mxfsrc_openssl_options})
    elseif(_step STREQUAL build)
      set(_command "${MXFSRC_MAKE}" "-j${_mxfsrc_jobs}")
    else()
      set(_command "${MXFSRC_MAKE}" install_dev)
    endif()
    execute_process(COMMAND ${_command} WORKING_DIRECTORY "${_mxfsrc_openssl_build}"
      OUTPUT_VARIABLE _out ERROR_VARIABLE _out RESULT_VARIABLE _result)
    file(APPEND "${_mxfsrc_openssl_log}" "${_out}")
    if(NOT _result EQUAL 0)
      message(FATAL_ERROR "OpenSSL ${_step} failed (${_result}), see ${_mxfsrc_openssl_log}")
    endif()
  endforeach()
  file(COPY_FILE "${openssl_source_SOURCE_DIR}/LICENSE.txt" "${_mxfsrc_openssl_root}/LICENSE.txt")
  file(WRITE "${_mxfsrc_openssl_stamp}" "${_mxfsrc_openssl_id}")
endif()

# For the find_package(OpenSSL) in curl's CMakeLists. FORCE: an existing build
# directory may have the system's shared OpenSSL cached.
set(OPENSSL_USE_STATIC_LIBS ON)
set(OPENSSL_ROOT_DIR "${_mxfsrc_openssl_root}" CACHE PATH "" FORCE)
set(OPENSSL_INCLUDE_DIR "${_mxfsrc_openssl_root}/include" CACHE PATH "" FORCE)
set(OPENSSL_SSL_LIBRARY "${_mxfsrc_openssl_root}/lib/libssl.a" CACHE FILEPATH "" FORCE)
set(OPENSSL_CRYPTO_LIBRARY "${_mxfsrc_openssl_root}/lib/libcrypto.a" CACHE FILEPATH "" FORCE)
