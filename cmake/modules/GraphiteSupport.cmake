# Where Graphite installs, and how its modules are added.

# The Swift resource directory's name for the system: `linux`.
if(NOT SWIFT_SYSTEM_NAME)
  string(TOLOWER "${CMAKE_SYSTEM_NAME}" SWIFT_SYSTEM_NAME)
endif()

# The directory of the resource directory that holds modules for the
# target's architecture. When cross compiling, set this (or
# CMAKE_SYSTEM_PROCESSOR) to the target's.
if(NOT SWIFT_SYSTEM_ARCH)
  set(SWIFT_SYSTEM_ARCH "${CMAKE_SYSTEM_PROCESSOR}")
endif()

set(GRAPHITE_INSTALL_LIBDIR "lib/swift/${SWIFT_SYSTEM_NAME}" CACHE STRING
  "Where libraries install, under the prefix")
set(GRAPHITE_INSTALL_SWIFTMODULEDIR "${GRAPHITE_INSTALL_LIBDIR}/${SWIFT_SYSTEM_ARCH}" CACHE STRING
  "Where Swift modules install, under the prefix")

# Adds one of Graphite's Swift libraries, named for its module, from the
# Swift sources in Sources/<name>.
#
#   graphite_add_library(<name>)
function(graphite_add_library name)
  file(GLOB_RECURSE sources CONFIGURE_DEPENDS
    ${PROJECT_SOURCE_DIR}/Sources/${name}/*.swift)
  add_library(${name} ${sources})

  set_target_properties(${name} PROPERTIES
    INTERFACE_INCLUDE_DIRECTORIES ${CMAKE_Swift_MODULE_DIRECTORY})

  install(TARGETS ${name}
    ARCHIVE DESTINATION ${GRAPHITE_INSTALL_LIBDIR}
    LIBRARY DESTINATION ${GRAPHITE_INSTALL_LIBDIR}
    RUNTIME DESTINATION bin)
  # With CMP0195 the module is a directory of files, one set a triple, and
  # without it two files. install(FILES) copies either, but configuring again
  # over a build rejects a directory unless its path starts with a generator
  # expression.
  set(modules $<1:${CMAKE_Swift_MODULE_DIRECTORY}>)
  install(FILES
      ${modules}/${name}.swiftmodule
      ${modules}/${name}.swiftdoc
    DESTINATION ${GRAPHITE_INSTALL_SWIFTMODULEDIR}
    OPTIONAL)
endfunction()
