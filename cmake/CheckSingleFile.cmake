# Test: PLUGIN depends only on libraries that are part of the system, i.e.
# FFmpeg, curl, OpenSSL and the MSVC runtime are inside it.
if(WIN32)
  get_filename_component(_dir "${LINKER}" DIRECTORY)
  execute_process(COMMAND "${_dir}/dumpbin.exe" /nologo /dependents "${PLUGIN}"
    OUTPUT_VARIABLE _out RESULT_VARIABLE _result)
  string(REGEX MATCHALL "[^ \r\n]+\\.[dD][lL][lL]" _deps "${_out}")
  list(FILTER _deps EXCLUDE REGEX "[/\\\\]")
  set(_allowed "^(kernel32|user32|advapi32|bcrypt|crypt32|ws2_32|secur32|iphlpapi|ole32|normaliz)\\.dll$")
else()
  execute_process(COMMAND readelf -d "${PLUGIN}" OUTPUT_VARIABLE _out RESULT_VARIABLE _result)
  string(REGEX MATCHALL "NEEDED[^\n]*\\[[^]]+\\]" _deps "${_out}")
  list(TRANSFORM _deps REPLACE ".*\\[(.*)\\]" "\\1")
  # The C/C++ runtime stays shared on purpose: hosts throw C++ exceptions
  # through the plugin, which needs one runtime for both.
  set(_allowed "^(libc|libm|libdl|libpthread|libstdc\\+\\+|libgcc_s|ld-linux-x86-64)\\.so\\.[0-9]+$")
endif()
if(NOT _result EQUAL 0 OR NOT _deps)
  message(FATAL_ERROR "Can't read the dependencies of ${PLUGIN}: ${_result}\n${_out}")
endif()
list(REMOVE_DUPLICATES _deps)
message(STATUS "${PLUGIN} depends on: ${_deps}")
foreach(_dep IN LISTS _deps)
  string(TOLOWER "${_dep}" _name)
  if(NOT _name MATCHES "${_allowed}")
    message(FATAL_ERROR "${PLUGIN} is not a single file: it needs ${_dep}")
  endif()
endforeach()
