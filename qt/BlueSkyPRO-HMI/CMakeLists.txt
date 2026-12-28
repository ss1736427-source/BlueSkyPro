cmake_minimum_required(VERSION 3.21)
project(BlueSkyPRO_HMI VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 REQUIRED COMPONENTS Core Quick Location Positioning Network Concurrent WebEngineQuick WebEngineCore WebChannel)
find_package(GDAL CONFIG REQUIRED)
find_package(PROJ CONFIG REQUIRED)

# GRIB2 decoding is optional for developer builds, but CI packages enable it explicitly.
option(BLUESKY_ENABLE_ECCODES "Build the ecCodes GRIB2 weather decoder" OFF)

# Bundle the pinned MapLibre GL JS runtime into the Qt resource system.
# This removes the application's runtime dependency on a third-party CDN.
set(MAPLIBRE_VERSION "6.21.0")
set(MAPLIBRE_ARCHIVE "${CMAKE_CURRENT_BINARY_DIR}/maplibre-gl-${MAPLIBRE_VERSION}.tgz")
set(MAPLIBRE_EXTRACT_DIR "${CMAKE_CURRENT_BINARY_DIR}/maplibre-npm")
file(DOWNLOAD
    "https://registry.npmjs.org/maplibre-gl/-/maplibre-gl-${MAPLIBRE_VERSION}.tgz"
    "${MAPLIBRE_ARCHIVE}"
    TLS_VERIFY ON
    STATUS MAPLIBRE_DOWNLOAD_STATUS
)
list(GET MAPLIBRE_DOWNLOAD_STATUS 0 MAPLIBRE_DOWNLOAD_CODE)
if(NOT MAPLIBRE_DOWNLOAD_CODE EQUAL 0)
    list(GET MAPLIBRE_DOWNLOAD_STATUS 1 MAPLIBRE_DOWNLOAD_MESSAGE)
    message(FATAL_ERROR "Failed to download pinned MapLibre GL JS ${MAPLIBRE_VERSION}: ${MAPLIBRE_DOWNLOAD_MESSAGE}")
endif()
file(ARCHIVE_EXTRACT INPUT "${MAPLIBRE_ARCHIVE}" DESTINATION "${MAPLIBRE_EXTRACT_DIR}")
set(MAPLIBRE_JS "${MAPLIBRE_EXTRACT_DIR}/package/dist/maplibre-gl.mjs")
set(MAPLIBRE_WORKER "${MAPLIBRE_EXTRACT_DIR}/package/dist/maplibre-gl-worker.mjs")
set(MAPLIBRE_CSS "${MAPLIBRE_EXTRACT_DIR}/package/dist/maplibre-gl.css")
if(NOT EXISTS "${MAPLIBRE_JS}" OR NOT EXISTS "${MAPLIBRE_WORKER}" OR NOT EXISTS "${MAPLIBRE_CSS}")
    message(FATAL_ERROR "Pinned MapLibre GL JS package is missing its dist JavaScript module, worker, or CSS file")
endif()
set_source_files_properties("${MAPLIBRE_JS}" PROPERTIES QT_RESOURCE_ALIAS "maplibre-gl.mjs")
set_source_files_properties("${MAPLIBRE_WORKER}" PROPERTIES QT_RESOURCE_ALIAS "maplibre-gl-worker.mjs")
set_source_files_properties("${MAPLIBRE_CSS}" PROPERTIES QT_RESOURCE_ALIAS "maplibre-gl.css")

qt_standard_project_setup(REQUIRES 6.5)

# Use the shared planning library as the single implementation of planning logic.
set(BLUESKY_BUILD_PLANNING_TESTS OFF CACHE BOOL "" FORCE)
# EXCLUDE_FROM_ALL keeps standalone planning test executables out of the HMI default build.
add_subdirectory(
    ${CMAKE_CURRENT_SOURCE_DIR}/../../04_SOFTWARE/PLANNING
    ${CMAKE_CURRENT_BINARY_DIR}/bluesky-planning
    EXCLUDE_FROM_ALL
)

qt_policy(SET QTP0004 NEW)

set_source_files_properties(qml/Theme.qml
    PROPERTIES QT_QML_SINGLETON_TYPE TRUE
)

qt_add_executable(appBlueSkyPRO
    src/main.cpp
    src/PlanningBridge.cpp
    src/PlanningBridge.h
    src/Mt01MappingBridge.cpp
    src/Mt01MappingBridge.h
    src/MissionTemplateResolver.cpp
    src/MissionTemplateResolver.h
    src/MissionTaskModuleAdvice.h
    src/VirtualFlightAssessmentBridge.cpp
    src/VirtualFlightAssessmentBridge.h
    src/ManualGeometryBridge.cpp
    src/ManualGeometryBridge.h
    src/ManualMissionModelAdapter.cpp
    src/ManualMissionModelAdapter.h
    src/RouteController.h
    src/TileCacheManager.cpp
    src/TileCacheManager.h
    src/MapTilerTerrainRgbDecoder.cpp
    src/MapTilerTerrainRgbDecoder.h
    src/TerrainRgbTileMatrix.cpp
    src/TerrainRgbTileMatrix.h
    src/SilTransitService.cpp
    src/SilTransitService.h
    src/TerrainDataService.cpp
    src/TerrainDataService.h
    src/TerrainRgbRouteSampler.cpp
    src/TerrainRgbRouteSampler.h
    src/GeoTiffTerrainReader.cpp
    src/GeoTiffTerrainReader.h
    src/CredentialVault.cpp
    src/CredentialVault.h
    src/FaaNmsClient.cpp
    src/FaaNmsClient.h
    src/WeatherDataService.cpp
    src/WeatherDataService.h
    src/PointWeatherService.cpp
    src/PointWeatherService.h
    ../../04_SOFTWARE/WEATHER/weather_provider_registry.cpp
    src/WeatherCalculationService.cpp
    src/WeatherCalculationService.h
    src/WeatherCoverageBridge.cpp
    src/WeatherCoverageBridge.h
    ../../04_SOFTWARE/WEATHER/weather_coverage_request.cpp
    ../../04_SOFTWARE/WEATHER/weather_coverage_request.hpp
    ../../04_SOFTWARE/WEATHER/gfs_forecast_availability_service.cpp
    ../../04_SOFTWARE/WEATHER/gfs_forecast_availability_service.hpp
    src/NotamGeometryEngine.cpp
    src/NotamGeometryEngine.h
)

qt_add_qml_module(appBlueSkyPRO
    URI BlueSky.PRO
    VERSION 1.0
    QML_FILES
        qml/App.qml
        qml/Main.qml
        qml/MainContent.qml
        qml/TopHeader.ui.qml
        qml/HeaderSector.ui.qml
        qml/LeftPanel.qml
        qml/FlightChart.ui.qml
        qml/GoogleMapView.qml
        qml/MapTilerWebMap.qml
        qml/RightPanel.ui.qml
        qml/RoleSelection.ui.qml
        qml/TaskCreation.ui.qml
        qml/MissionProfileWindow.qml
        qml/ThreeDMappingProfile.qml
        qml/UAVFleetPanel.qml
        qml/UavReferenceCatalog.qml
        qml/UavReferenceCatalog.js
        qml/SilRouteEditor.js
        qml/UAVFleetPanelForm.ui.qml
        qml/BottomToolbar.qml
        qml/ContextOverlay.ui.qml
        qml/ToolContext.ui.qml
        qml/IntegrationConsole.qml
        qml/PointWeatherCard.qml
        qml/ExternalIntegrationsWorkspace.qml
        qml/AdminWorkspace.qml
        qml/VirtualFlightTestConsole.qml
        qml/PanelSettingsButton.ui.qml
        qml/PanelSettingsPopup.qml
        qml/Theme.qml
    RESOURCES
        qml/icons8-menu-24.svg
        qml/assets/uav_multirotor.svg
        qml/assets/uav_fixed_wing.svg
        qml/assets/uav_heavy_multirotor.svg
        qml/assets/uav_vtol.svg
)

set_source_files_properties(qml/FixedVolumes.mjs PROPERTIES QT_RESOURCE_ALIAS "FixedVolumes.mjs")
set_source_files_properties(qml/RouteElevation.mjs PROPERTIES QT_RESOURCE_ALIAS "RouteElevation.mjs")
set_source_files_properties(vendor/earcut.mjs PROPERTIES QT_RESOURCE_ALIAS "earcut.mjs")
qt_add_resources(appBlueSkyPRO maplibre_vendor
    PREFIX "/"
    FILES
        qml/FixedVolumes.mjs
        qml/RouteElevation.mjs
        vendor/earcut.mjs
        "${MAPLIBRE_JS}"
        "${MAPLIBRE_WORKER}"
        "${MAPLIBRE_CSS}"
)

target_compile_features(appBlueSkyPRO PRIVATE cxx_std_20)
target_include_directories(appBlueSkyPRO PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../.. ${CMAKE_CURRENT_SOURCE_DIR}/../../04_SOFTWARE/WEATHER)
target_link_libraries(appBlueSkyPRO PRIVATE bluesky_planning Qt6::Core Qt6::Quick Qt6::Location Qt6::Positioning Qt6::Network Qt6::Concurrent Qt6::WebEngineQuick Qt6::WebEngineCore Qt6::WebChannel GDAL::GDAL PROJ::proj)

# BLUESKY_ENABLE_ECCODES is consumed by bluesky_planning above. Its public
# compile definition and ecCodes link dependency propagate to the HMI runtime.

if(WIN32)
    target_link_libraries(appBlueSkyPRO PRIVATE Advapi32)
endif()

enable_testing()

# HMI CI disables standalone planning tests; run the same decoder contract here.
foreach(contract IN ITEMS vertical_launch_recovery vertical_route_builder sil_transit)
    add_executable(${contract}_test ../../04_SOFTWARE/PLANNING/${contract}_test.cpp)
    target_link_libraries(${contract}_test PRIVATE bluesky_planning)
    target_compile_options(${contract}_test PRIVATE
        "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
        "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>")
    add_test(NAME ${contract}_contract COMMAND ${contract}_test)
endforeach()

add_executable(maptiler_buildings_decoder_test ../../04_SOFTWARE/PLANNING/maptiler_buildings_decoder_test.cpp)
target_link_libraries(maptiler_buildings_decoder_test PRIVATE bluesky_planning)
target_compile_options(maptiler_buildings_decoder_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME maptiler_buildings_decoder_contract COMMAND maptiler_buildings_decoder_test)

add_executable(geotiff_terrain_reader_test
    tests/GeoTiffTerrainReaderTest.cpp
    src/GeoTiffTerrainReader.cpp
    src/GeoTiffTerrainReader.h
    ../../04_SOFTWARE/PLANNING/terrain_profile_validator.hpp
    ../../04_SOFTWARE/PLANNING/mission_lifecycle_terrain_adapter.hpp
)
target_include_directories(geotiff_terrain_reader_test PRIVATE
    src
    ../../04_SOFTWARE/PLANNING
)
target_link_libraries(geotiff_terrain_reader_test PRIVATE
    Qt6::Core
    GDAL::GDAL
)
target_compile_features(geotiff_terrain_reader_test PRIVATE cxx_std_20)
target_compile_options(geotiff_terrain_reader_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME geotiff_terrain_reader_contract COMMAND geotiff_terrain_reader_test)

add_executable(tile_cache_manager_test
    tests/TileCacheManagerTest.cpp
    src/TileCacheManager.cpp
    src/TileCacheManager.h
)
target_link_libraries(tile_cache_manager_test PRIVATE Qt6::Network)
add_test(NAME tile_cache_manager_contract COMMAND tile_cache_manager_test)

add_executable(maptiler_terrain_rgb_decoder_test
    tests/MapTilerTerrainRgbDecoderTest.cpp
    src/MapTilerTerrainRgbDecoder.cpp
    src/MapTilerTerrainRgbDecoder.h
)
target_link_libraries(maptiler_terrain_rgb_decoder_test PRIVATE Qt6::Core Qt6::Gui)
target_include_directories(maptiler_terrain_rgb_decoder_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_compile_features(maptiler_terrain_rgb_decoder_test PRIVATE cxx_std_20)
target_compile_options(maptiler_terrain_rgb_decoder_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME maptiler_terrain_rgb_decoder_contract COMMAND maptiler_terrain_rgb_decoder_test)
add_executable(terrain_download_policy_test tests/TerrainDownloadPolicyTest.cpp)
target_compile_features(terrain_download_policy_test PRIVATE cxx_std_17)
target_compile_options(terrain_download_policy_test PRIVATE
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>")
add_test(NAME terrain_download_policy_contract COMMAND terrain_download_policy_test)
find_program(BLUESKY_NODE_EXECUTABLE NAMES node nodejs)
if(BLUESKY_NODE_EXECUTABLE)
    add_test(NAME route_hmi_screen_contract COMMAND "${BLUESKY_NODE_EXECUTABLE}"
        "${CMAKE_CURRENT_SOURCE_DIR}/tests/RouteHmiContractTest.mjs")
    add_test(NAME task_composition_hmi_contract COMMAND "${BLUESKY_NODE_EXECUTABLE}"
        "${CMAKE_CURRENT_SOURCE_DIR}/tests/TaskCompositionHmiContractTest.mjs")
endif()


add_executable(terrain_data_service_contract_test
    tests/TerrainDataServiceContractTest.cpp
    src/TerrainDataService.cpp
    src/TerrainDataService.h
    src/MapTilerTerrainRgbDecoder.cpp
    src/MapTilerTerrainRgbDecoder.h
    src/TerrainRgbTileMatrix.cpp
    src/TerrainRgbTileMatrix.h
    src/TerrainRgbRouteSampler.cpp
    src/TerrainRgbRouteSampler.h
)
target_include_directories(terrain_data_service_contract_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(terrain_data_service_contract_test PRIVATE Qt6::Core Qt6::Gui Qt6::Network Qt6::Concurrent)
target_compile_features(terrain_data_service_contract_test PRIVATE cxx_std_20)
add_test(NAME terrain_data_service_contract COMMAND terrain_data_service_contract_test)

add_executable(terrain_following_profile_test ../../04_SOFTWARE/PLANNING/terrain_following_profile_test.cpp)
target_compile_features(terrain_following_profile_test PRIVATE cxx_std_20)
add_test(NAME terrain_following_profile_contract COMMAND terrain_following_profile_test)

add_executable(terrain_rgb_tile_matrix_test
    tests/TerrainRgbTileMatrixTest.cpp
    src/TerrainRgbTileMatrix.cpp
    src/TerrainRgbTileMatrix.h
)
target_link_libraries(terrain_rgb_tile_matrix_test PRIVATE Qt6::Core)
target_include_directories(terrain_rgb_tile_matrix_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_compile_features(terrain_rgb_tile_matrix_test PRIVATE cxx_std_20)
target_compile_options(terrain_rgb_tile_matrix_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME terrain_rgb_tile_matrix_contract COMMAND terrain_rgb_tile_matrix_test)

add_executable(mt01_mapping_bridge_test
    tests/Mt01MappingBridgeTest.cpp
    src/Mt01MappingBridge.cpp
    src/Mt01MappingBridge.h
    src/NotamGeometryEngine.cpp
    src/NotamGeometryEngine.h
)
target_include_directories(mt01_mapping_bridge_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../.. ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(mt01_mapping_bridge_test PRIVATE bluesky_planning Qt6::Core GDAL::GDAL PROJ::proj)
target_compile_features(mt01_mapping_bridge_test PRIVATE cxx_std_20)
target_compile_options(mt01_mapping_bridge_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME mt01_mapping_bridge_contract COMMAND mt01_mapping_bridge_test)

add_executable(route_controller_test
    tests/RouteControllerTest.cpp
    src/RouteController.h
)
target_include_directories(route_controller_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../..)
target_link_libraries(route_controller_test PRIVATE Qt6::Core)
add_test(NAME route_controller_fail_closed_contract COMMAND route_controller_test)

# Python Planning Core cannot grant READY: verify the HMI bridge keeps the
# candidate visible but blocks external release claims pending C++ lifecycle finalization.
add_executable(planning_bridge_readiness_gate_test
    tests/PlanningBridgeReadinessGateTest.cpp
    src/PlanningBridge.cpp
    src/PlanningBridge.h
    ../../04_SOFTWARE/PLANNING/mission_lifecycle.hpp
    ../../04_SOFTWARE/PLANNING/mission_lifecycle_owner.hpp
)
target_link_libraries(planning_bridge_readiness_gate_test PRIVATE bluesky_planning Qt6::Core)
target_include_directories(planning_bridge_readiness_gate_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_compile_features(planning_bridge_readiness_gate_test PRIVATE cxx_std_20)
target_compile_options(planning_bridge_readiness_gate_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME planning_bridge_readiness_gate_contract
    COMMAND planning_bridge_readiness_gate_test)

# Keep the mission lifecycle gate in the HMI CI test set even when the shared
# planning subdirectory is built with BLUESKY_BUILD_PLANNING_TESTS=OFF.
add_executable(mission_lifecycle_contract_test
    ../../04_SOFTWARE/PLANNING/mission_lifecycle.hpp
    ../../04_SOFTWARE/PLANNING/mission_lifecycle_test.cpp
    ../../04_SOFTWARE/PLANNING/mission_lifecycle_route_adapter.hpp
    ../../04_SOFTWARE/PLANNING/mission_lifecycle_notam_adapter.hpp
    ../../04_SOFTWARE/PLANNING/mission_lifecycle_vehicle_adapter.hpp
    ../../04_SOFTWARE/PLANNING/mission_lifecycle_weather_adapter.hpp
)
target_include_directories(mission_lifecycle_contract_test PRIVATE
    ../../04_SOFTWARE/PLANNING
)
target_link_libraries(mission_lifecycle_contract_test PRIVATE bluesky_planning)
target_compile_features(mission_lifecycle_contract_test PRIVATE cxx_std_20)
target_compile_options(mission_lifecycle_contract_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME mission_lifecycle_contract COMMAND mission_lifecycle_contract_test)
set_tests_properties(mission_lifecycle_contract PROPERTIES LABELS "planning;lifecycle" TIMEOUT 30)

add_executable(mission_lifecycle_terrain_adapter_contract_test
    ../../04_SOFTWARE/PLANNING/mission_lifecycle_terrain_adapter_test.cpp
    ../../04_SOFTWARE/PLANNING/mission_lifecycle_terrain_adapter.hpp
)
target_include_directories(mission_lifecycle_terrain_adapter_contract_test PRIVATE
    ../../04_SOFTWARE/PLANNING
)
target_link_libraries(mission_lifecycle_terrain_adapter_contract_test PRIVATE bluesky_planning)
target_compile_features(mission_lifecycle_terrain_adapter_contract_test PRIVATE cxx_std_20)
target_compile_options(mission_lifecycle_terrain_adapter_contract_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME mission_lifecycle_terrain_adapter_contract
    COMMAND mission_lifecycle_terrain_adapter_contract_test)
set_tests_properties(mission_lifecycle_terrain_adapter_contract
    PROPERTIES LABELS "planning;lifecycle;terrain;dem" TIMEOUT 30)

add_executable(notam_geometry_engine_test
    tests/NotamGeometryEngineTest.cpp
    src/NotamGeometryEngine.cpp
    src/NotamGeometryEngine.h
)
target_link_libraries(notam_geometry_engine_test PRIVATE Qt6::Core GDAL::GDAL PROJ::proj)
target_compile_options(notam_geometry_engine_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME notam_geometry_engine_contract COMMAND notam_geometry_engine_test)

add_executable(manual_mission_model_adapter_test
    tests/ManualMissionModelAdapterTest.cpp
    src/ManualMissionModelAdapter.cpp
    src/ManualMissionModelAdapter.h
)
target_include_directories(manual_mission_model_adapter_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../.. ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(manual_mission_model_adapter_test PRIVATE Qt6::Core Qt6::Qml)
qt_add_resources(manual_mission_model_adapter_test "virtual_aircraft_catalog"
    PREFIX "/" FILES qml/UavReferenceCatalog.js)
target_compile_options(manual_mission_model_adapter_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME manual_mission_model_adapter_contract COMMAND manual_mission_model_adapter_test)

add_executable(sil_route_editor_test tests/SilRouteEditorTest.cpp)
target_link_libraries(sil_route_editor_test PRIVATE Qt6::Core Qt6::Qml)
target_compile_features(sil_route_editor_test PRIVATE cxx_std_20)
qt_add_resources(sil_route_editor_test "sil_route_editor_js" PREFIX "/" FILES qml/SilRouteEditor.js)
add_test(NAME sil_route_editor_contract COMMAND sil_route_editor_test)


add_executable(mission_template_resolver_test
    tests/MissionTemplateResolverTest.cpp
    src/MissionTemplateResolver.cpp
    src/MissionTemplateResolver.h
)
target_include_directories(mission_template_resolver_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(mission_template_resolver_test PRIVATE Qt6::Core)
add_test(NAME mission_template_resolver_contract COMMAND mission_template_resolver_test)

add_executable(mission_task_module_advice_test tests/MissionTaskModuleAdviceTest.cpp)
target_include_directories(mission_task_module_advice_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_compile_features(mission_task_module_advice_test PRIVATE cxx_std_17)
target_compile_options(mission_task_module_advice_test PRIVATE
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>")
add_test(NAME mission_task_module_advice_contract COMMAND mission_task_module_advice_test)

add_executable(virtual_flight_assessment_bridge_test
    tests/VirtualFlightAssessmentBridgeTest.cpp
    src/VirtualFlightAssessmentBridge.cpp
    src/VirtualFlightAssessmentBridge.h
    src/ManualMissionModelAdapter.cpp
    src/ManualMissionModelAdapter.h
    ../../04_SOFTWARE/PLANNING/manual_route_candidate_builder.cpp
    ../../04_SOFTWARE/PLANNING/manual_route_candidate_assessment.cpp
    ../../04_SOFTWARE/PLANNING/constrained_open_space.cpp
    ../../04_SOFTWARE/PLANNING/notam_prohibited_zone_validator.cpp
    ../../04_SOFTWARE/PLANNING/route_constraint_validator.cpp
)
target_compile_features(virtual_flight_assessment_bridge_test PRIVATE cxx_std_20)
target_include_directories(virtual_flight_assessment_bridge_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../.. ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(virtual_flight_assessment_bridge_test PRIVATE Qt6::Core)
target_compile_options(virtual_flight_assessment_bridge_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME virtual_flight_assessment_bridge_contract COMMAND virtual_flight_assessment_bridge_test)

set_target_properties(appBlueSkyPRO PROPERTIES
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
)

add_executable(credential_vault_test
    tests/CredentialVaultTest.cpp
    src/CredentialVault.cpp
    src/CredentialVault.h
)
target_link_libraries(credential_vault_test PRIVATE Qt6::Core)
if(WIN32)
    target_link_libraries(credential_vault_test PRIVATE Advapi32)
endif()
if(WIN32)
    add_test(NAME credential_vault_process_write COMMAND credential_vault_test write)
    add_test(NAME credential_vault_process_read COMMAND credential_vault_test read)
    add_test(NAME credential_vault_process_delete COMMAND credential_vault_test delete)
    set_tests_properties(credential_vault_process_read PROPERTIES DEPENDS credential_vault_process_write)
    set_tests_properties(credential_vault_process_delete PROPERTIES DEPENDS credential_vault_process_read)
else()
    add_test(NAME credential_vault_fail_closed COMMAND credential_vault_test)
endif()

add_executable(weather_calculation_service_test
    tests/WeatherCalculationServiceTest.cpp
    src/WeatherCalculationService.cpp
    src/WeatherCalculationService.h
)
target_include_directories(weather_calculation_service_test PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/../..
    ${CMAKE_CURRENT_SOURCE_DIR}/../../04_SOFTWARE/WEATHER
)
target_link_libraries(weather_calculation_service_test PRIVATE bluesky_planning Qt6::Core Qt6::Concurrent)
if(BLUESKY_ENABLE_ECCODES)
    # The decoder and trajectory pipeline are compiled once into bluesky_planning.
    # This contract test links that implementation and verifies real GRIB2 U/V
    # decoding plus route-level weather evaluation using generated fixture files.
    find_path(ECCODES_INCLUDE_DIR eccodes.h REQUIRED)
    add_executable(grib2_decoder_contract_test
        ../../04_SOFTWARE/WEATHER/tests/grib2_decoder_contract_test.cpp
    )
    target_include_directories(grib2_decoder_contract_test PRIVATE ${ECCODES_INCLUDE_DIR})
    target_link_libraries(grib2_decoder_contract_test PRIVATE bluesky_planning)
    target_compile_features(grib2_decoder_contract_test PRIVATE cxx_std_20)
    target_compile_options(grib2_decoder_contract_test PRIVATE
        "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
        "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
    )
    add_test(NAME grib2_decoder_contract COMMAND grib2_decoder_contract_test)
endif()
target_compile_features(weather_calculation_service_test PRIVATE cxx_std_20)
target_compile_options(weather_calculation_service_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME weather_calculation_service_contract COMMAND weather_calculation_service_test)

# Verify the agreed planning order: generate candidates without weather,
# assess each candidate, then re-rank using corrected time/energy. This test
# was previously present in PLANNING but excluded from the HMI CI test graph.
add_executable(orchestrator_weather_integration_test
    ../../04_SOFTWARE/PLANNING/orchestrator/algorithm_orchestrator_weather_test.cpp
)
target_link_libraries(orchestrator_weather_integration_test PRIVATE bluesky_planning)
target_compile_features(orchestrator_weather_integration_test PRIVATE cxx_std_20)
target_compile_options(orchestrator_weather_integration_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME orchestrator_weather_candidate_rerank_contract
         COMMAND orchestrator_weather_integration_test)

add_executable(point_weather_service_test
    tests/PointWeatherServiceTest.cpp
    src/PointWeatherService.cpp
    src/PointWeatherService.h
)
target_include_directories(point_weather_service_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(point_weather_service_test PRIVATE Qt6::Core Qt6::Network)
add_test(NAME point_weather_service_contract COMMAND point_weather_service_test)

add_executable(weather_data_service_test
    tests/WeatherDataServiceTest.cpp
    src/WeatherDataService.cpp
    src/WeatherDataService.h
    ../../04_SOFTWARE/WEATHER/weather_provider_registry.cpp
    ../../04_SOFTWARE/WEATHER/gfs_forecast_planner.cpp
)
target_include_directories(weather_data_service_test PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/../../04_SOFTWARE/WEATHER
)
target_compile_features(weather_data_service_test PRIVATE cxx_std_20)
foreach(weather_test IN ITEMS weather_data_service_test point_weather_service_test)
    target_compile_options(${weather_test} PRIVATE
        "$<$<CXX_COMPILER_ID:GNU,Clang,AppleClang>:-UNDEBUG>"
        "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>")
endforeach()
target_link_libraries(weather_data_service_test PRIVATE Qt6::Core Qt6::Network)
add_test(NAME weather_data_service_contract COMMAND weather_data_service_test)

add_executable(weather_coverage_bridge_test
    tests/WeatherCoverageBridgeTest.cpp
    src/WeatherCoverageBridge.cpp
    src/WeatherCoverageBridge.h
    ../../04_SOFTWARE/WEATHER/weather_coverage_request.cpp
    ../../04_SOFTWARE/WEATHER/weather_coverage_request.hpp
)
target_include_directories(weather_coverage_bridge_test PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../..
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/../../04_SOFTWARE/WEATHER
)
target_link_libraries(weather_coverage_bridge_test PRIVATE Qt6::Core)
target_compile_features(weather_coverage_bridge_test PRIVATE cxx_std_20)
target_compile_options(weather_coverage_bridge_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME weather_coverage_bridge_contract COMMAND weather_coverage_bridge_test)
