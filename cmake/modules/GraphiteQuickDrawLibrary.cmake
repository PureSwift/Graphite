# libQuickDraw: QuickDraw's C API, for programs written against the classic
# Macintosh's Quickdraw.h, over Graphite2D and GraphiteText.
#
# One shared library, from GraphiteQuickDrawABI's Swift and CQuickDraw's stubs,
# exporting exactly the functions the headers declare: the ELF version script or
# the Mach-O exported symbols list that Tools/quickdraw-abi/generate-abi.py
# writes hides everything else, Swift's symbols included. Its headers install
# under include/QuickDraw, so a program includes <Quickdraw.h> with
# -I<prefix>/include/QuickDraw.
#
# After swift-scene's QuickDraw3DLibrary.cmake.
#
#   graphite_add_quickdraw_library(<engine target>...)

include(GNUInstallDirs)

function(graphite_add_quickdraw_library)
  set(source_dir ${PROJECT_SOURCE_DIR}/Sources)
  file(GLOB abi_sources CONFIGURE_DEPENDS ${source_dir}/GraphiteQuickDrawABI/*.swift)

  add_library(QuickDraw SHARED ${abi_sources}
    ${source_dir}/CQuickDraw/stubs.c ${source_dir}/CQuickDraw/support.c)
  set_target_properties(QuickDraw PROPERTIES
    Swift_MODULE_NAME GraphiteQuickDrawABI
    # The link the Swift driver does, which brings the Swift runtime.
    LINKER_LANGUAGE Swift
    VERSION 1.0.0
    SOVERSION 1)
  if(BUILD_SHARED_LIBS)
    # Graphite's modules install in the Swift resource directory.
    file(RELATIVE_PATH modules "/prefix/${CMAKE_INSTALL_LIBDIR}" "/prefix/${GRAPHITE_INSTALL_LIBDIR}")
    set_property(TARGET QuickDraw PROPERTY INSTALL_RPATH
      "$<IF:$<BOOL:${APPLE}>,@loader_path,$ORIGIN>/${modules}")
  endif()
  # The headers for the C, and their module map for the Swift.
  target_include_directories(QuickDraw PRIVATE ${source_dir}/CQuickDraw/include)
  target_link_libraries(QuickDraw PRIVATE ${ARGN})

  if(APPLE)
    # CMake gives a Swift link no Mach-O versions of its own.
    target_link_options(QuickDraw PRIVATE
      "LINKER:-exported_symbols_list,${source_dir}/CQuickDraw/QuickDraw.exp"
      "LINKER:-compatibility_version,1.0.0"
      "LINKER:-current_version,1.0.0")
  else()
    target_link_options(QuickDraw PRIVATE
      "LINKER:--version-script=${source_dir}/CQuickDraw/QuickDraw.vers")
  endif()
  set_property(TARGET QuickDraw APPEND PROPERTY LINK_DEPENDS
    ${source_dir}/CQuickDraw/QuickDraw.exp ${source_dir}/CQuickDraw/QuickDraw.vers)

  install(TARGETS QuickDraw
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
  install(FILES
    ${source_dir}/CQuickDraw/include/Quickdraw.h
    ${source_dir}/CQuickDraw/include/QuickdrawCarbon.h
    ${source_dir}/CQuickDraw/include/QuickdrawFonts.h
    ${source_dir}/CQuickDraw/include/QuickdrawLowMemory.h
    ${source_dir}/CQuickDraw/include/QuickdrawDisplays.h
    ${source_dir}/CQuickDraw/include/QuickdrawATSUI.h
    ${source_dir}/CQuickDraw/include/QuickdrawFontSync.h
    ${source_dir}/CQuickDraw/include/QuickdrawColorSync.h
    ${source_dir}/CQuickDraw/include/QuickDrawTypes.h
    DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/QuickDraw)
endfunction()
