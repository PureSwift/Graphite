# The Toolbox managers, each a library of its own, as Package.swift has them.

graphite_add_library(GraphiteCore)

graphite_add_library(GraphiteTasks)
target_link_libraries(GraphiteTasks PUBLIC GraphiteCore)

graphite_add_library(GraphiteFiles)
target_link_libraries(GraphiteFiles PUBLIC GraphiteCore System)

graphite_add_library(GraphiteResources)
target_link_libraries(GraphiteResources PUBLIC GraphiteCore GraphiteFiles)

graphite_add_library(GraphiteEvents)
target_link_libraries(GraphiteEvents PUBLIC GraphiteCore)

graphite_add_library(GraphiteAutomation)
target_link_libraries(GraphiteAutomation PUBLIC GraphiteCore GraphiteFiles GraphiteEvents)

graphite_add_library(Graphite2D)
target_link_libraries(Graphite2D PUBLIC GraphiteCore GraphiteFiles GraphiteResources)

graphite_add_library(GraphiteText)
target_link_libraries(GraphiteText PUBLIC GraphiteCore Graphite2D)
if(GRAPHITE_FREETYPE)
  target_compile_definitions(GraphiteText PRIVATE FreeType)
  target_link_libraries(GraphiteText PUBLIC FreeTypeSwift)
endif()

graphite_add_library(GraphiteSound)
target_link_libraries(GraphiteSound PUBLIC GraphiteCore)

graphite_add_library(GraphiteMovieFile)
target_link_libraries(GraphiteMovieFile PUBLIC GraphiteCore)

graphite_add_library(GraphiteWindows)
target_link_libraries(GraphiteWindows PUBLIC GraphiteCore Graphite2D GraphiteAppearance)

graphite_add_library(GraphiteMenus)
target_link_libraries(GraphiteMenus PUBLIC
  GraphiteCore Graphite2D GraphiteAppearance GraphiteText)

graphite_add_library(GraphiteControls)
target_link_libraries(GraphiteControls PUBLIC
  GraphiteCore Graphite2D GraphiteAppearance GraphiteText GraphiteViews)

graphite_add_library(GraphiteViews)
target_link_libraries(GraphiteViews PUBLIC GraphiteCore Graphite2D)

graphite_add_library(GraphiteAppearance)
target_link_libraries(GraphiteAppearance PUBLIC GraphiteCore Graphite2D)

graphite_add_library(GraphiteDialogs)
target_link_libraries(GraphiteDialogs PUBLIC
  GraphiteCore Graphite2D GraphiteText GraphiteWindows GraphiteControls GraphiteResources GraphiteEvents)

graphite_add_library(GraphiteLists)
target_link_libraries(GraphiteLists PUBLIC GraphiteCore)

graphite_add_library(GraphiteScrap)
target_link_libraries(GraphiteScrap PUBLIC GraphiteCore)

graphite_add_library(GraphiteNavigation)
target_link_libraries(GraphiteNavigation PUBLIC GraphiteCore GraphiteFiles GraphiteDialogs)

graphite_add_library(GraphiteMemory)
target_link_libraries(GraphiteMemory PUBLIC GraphiteCore)

graphite_add_library(GraphiteMixedMode)
target_link_libraries(GraphiteMixedMode PUBLIC GraphiteCore GraphiteMemory)

graphite_add_library(GraphiteDrawSprocket)
target_link_libraries(GraphiteDrawSprocket PUBLIC GraphiteCore Graphite2D)

graphite_add_library(GraphiteQuickTime)
target_link_libraries(GraphiteQuickTime PUBLIC GraphiteCore Graphite2D)

graphite_add_library(GraphiteInputSprocket)
target_link_libraries(GraphiteInputSprocket PUBLIC GraphiteCore GraphiteEvents)

# The umbrella, which re-exports the managers.
graphite_add_library(Graphite)
target_link_libraries(Graphite PUBLIC
  GraphiteCore GraphiteTasks GraphiteFiles GraphiteResources GraphiteAutomation
  Graphite2D GraphiteText GraphiteSound GraphiteWindows GraphiteMenus
  GraphiteControls GraphiteViews GraphiteAppearance GraphiteDialogs GraphiteEvents
  GraphiteLists GraphiteScrap GraphiteDrawSprocket GraphiteInputSprocket GraphiteQuickTime GraphiteNavigation)

# Graphite's windows on screen, drawn and hosted by the installed Cacao.
if(GRAPHITE_BUILD_CACAO)
  graphite_add_library(GraphiteCacaoRenderer)
  target_link_libraries(GraphiteCacaoRenderer PUBLIC
    GraphiteCore Graphite2D GraphiteWindows GraphiteControls GraphiteDialogs
    CacaoRender)

  graphite_add_library(GraphiteCacaoHost)
  target_link_libraries(GraphiteCacaoHost PUBLIC
    GraphiteCore GraphiteWindows GraphiteDialogs GraphiteEvents
    GraphiteCacaoRenderer CacaoHost CacaoRender)
endif()

# QuickDraw's C API, for programs written in C.
if(GRAPHITE_BUILD_QUICKDRAW)
  include(GraphiteQuickDrawLibrary)
  graphite_add_quickdraw_library(Graphite2D GraphiteText)
endif()
