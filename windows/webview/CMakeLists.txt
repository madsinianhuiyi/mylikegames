# A separate short-lived view keeps the app offline unless a user requests it.
include(FetchContent)
FetchContent_Declare(star_webview2
  URL "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.2903.40/microsoft.web.webview2.1.0.2903.40.nupkg"
  DOWNLOAD_NAME webview2.zip
  URL_HASH SHA256=ef128016dd1e51c59178c827ed5b8aa3322c57afa8675d930f8109505542ad74)
FetchContent_MakeAvailable(star_webview2)
set(WV "${star_webview2_SOURCE_DIR}")
add_executable(StarSource WIN32 source_window.c)
target_include_directories(StarSource PRIVATE "${WV}/build/native/include")
target_link_libraries(StarSource PRIVATE ole32 shell32 uuid shlwapi winhttp)
if(MSVC)
  target_compile_options(StarSource PRIVATE /utf-8)
endif()
add_dependencies(${BINARY_NAME} StarSource)
install(TARGETS StarSource RUNTIME DESTINATION "${INSTALL_BUNDLE_LIB_DIR}/webview" COMPONENT Runtime)
install(FILES "${WV}/build/native/x64/WebView2Loader.dll" "${WV}/LICENSE.txt" "${WV}/NOTICE.txt"
  DESTINATION "${INSTALL_BUNDLE_LIB_DIR}/webview" COMPONENT Runtime)
