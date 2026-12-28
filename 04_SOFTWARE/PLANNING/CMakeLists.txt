cmake_minimum_required(VERSION 3.20)
project(BlueSkyPlanning LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(BLUESKY_ENABLE_ECCODES "Build the ecCodes GRIB2 decoder into planning" OFF)

add_library(bluesky_planning
    mission_lifecycle.cpp
    mission_lifecycle_owner.cpp
    command_lifecycle_runtime.cpp
    mission_transfer_runtime.cpp
    capability_execution_integration.cpp
    parameter_configuration_runtime.cpp
    solvers/astar_solver.cpp
    solvers/dijkstra_solver.cpp
    coverage_path_planner.cpp
    notam_geometry_adapter.cpp
    maptiler_buildings_decoder.cpp
    vertical_launch_recovery.cpp
    vertical_route_builder.cpp
    sil_transit.cpp
    mt01_mapping_pipeline.cpp
    mt01_kinematic_geometry_builder.cpp
    variable_speed_profile.cpp
    mt01_route_candidate_builder.cpp
    mt01_weather_performance_adapter.cpp
    mt01_weather_candidate_assessor.cpp
    orchestrator/algorithm_orchestrator.cpp
    benchmarks/solver_benchmark_runner.cpp
    adapter/universal_adapter_registry.cpp
    compiler/mission_compiler.cpp
    manual_route_candidate_builder.cpp
    manual_route_candidate_assessment.cpp
    constrained_open_space.cpp
    constrained_planning_graph.cpp
    wind_performance_trajectory.cpp
    multi_uav_conflict.cpp
    multi_uav_sequencing.cpp
    multi_uav_conflict_resolution.cpp
    candidate_comparison.cpp
    selected_route_set.cpp
    route_constraint_validator.cpp
    terrain_profile_validator.cpp
    flight_safety_constraints.cpp
    flight_profile.cpp
    vehicle_mission_compiler.cpp
    notam_prohibited_zone_validator.cpp
    final_planning_integrity.cpp
    multi_uav_zonal_planning.cpp
    zonal_route_graph.cpp
    dubins_turn_connector.cpp
    ../WEATHER/wind_interpolator.cpp
    ../WEATHER/route_wind_adapter.cpp
    ../WEATHER/weather_trajectory_calculator.cpp
    ../WEATHER/weather_candidate_assessor.cpp
    ../WEATHER/gfs_forecast_planner.cpp
    ../WEATHER/weather_applicability_policy.cpp
)

target_include_directories(bluesky_planning PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}
    ${CMAKE_CURRENT_SOURCE_DIR}/../WEATHER
)

if(BLUESKY_ENABLE_ECCODES)
    find_path(ECCODES_INCLUDE_DIR eccodes.h REQUIRED)
    find_library(ECCODES_LIBRARY NAMES eccodes REQUIRED)
    target_sources(bluesky_planning PRIVATE
        ../WEATHER/grib2_decoder.cpp
        ../WEATHER/grib2_weather_pipeline.cpp
    )
    target_include_directories(bluesky_planning PRIVATE ${ECCODES_INCLUDE_DIR})
    target_link_libraries(bluesky_planning PUBLIC ${ECCODES_LIBRARY})
    target_compile_definitions(bluesky_planning PUBLIC BLUESKY_HAVE_ECCODES=1)
endif()

target_compile_features(bluesky_planning PUBLIC cxx_std_20)

option(BLUESKY_BUILD_PLANNING_TESTS "Build standalone planning test executables" ON)
if(BLUESKY_BUILD_PLANNING_TESTS)
    enable_testing()

foreach(contract IN ITEMS vertical_launch_recovery vertical_route_builder sil_transit)
    add_executable(${contract}_test ${contract}_test.cpp)
    target_link_libraries(${contract}_test PRIVATE bluesky_planning)
    target_compile_options(${contract}_test PRIVATE
        "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
        "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>")
    add_test(NAME ${contract}_contract COMMAND ${contract}_test)
endforeach()

add_executable(maptiler_buildings_decoder_test maptiler_buildings_decoder_test.cpp)
target_link_libraries(maptiler_buildings_decoder_test PRIVATE bluesky_planning)
add_test(NAME maptiler_buildings_decoder_contract COMMAND maptiler_buildings_decoder_test)

add_executable(dubins_turn_connector_test dubins_turn_connector_test.cpp)
target_link_libraries(dubins_turn_connector_test PRIVATE bluesky_planning)

add_executable(coverage_path_planner_test coverage_path_planner_test.cpp)
target_link_libraries(coverage_path_planner_test PRIVATE bluesky_planning)

add_executable(mt01_mapping_pipeline_test mt01_mapping_pipeline_test.cpp)
target_link_libraries(mt01_mapping_pipeline_test PRIVATE bluesky_planning)

add_executable(mt01_kinematic_geometry_builder_test mt01_kinematic_geometry_builder_test.cpp)
target_link_libraries(mt01_kinematic_geometry_builder_test PRIVATE bluesky_planning)

add_executable(mt01_weather_performance_adapter_test mt01_weather_performance_adapter_test.cpp)
target_link_libraries(mt01_weather_performance_adapter_test PRIVATE bluesky_planning)
target_compile_options(mt01_weather_performance_adapter_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)

add_executable(astar_dijkstra_benchmark
    tests/astar_dijkstra_benchmark.cpp
)
target_link_libraries(astar_dijkstra_benchmark PRIVATE bluesky_planning)

add_executable(orchestrator_integration_test
    orchestrator/algorithm_orchestrator_test.cpp
)
target_link_libraries(orchestrator_integration_test PRIVATE bluesky_planning)

add_executable(orchestrator_route_validation_test
    orchestrator/algorithm_orchestrator_route_validation_test.cpp
)
target_link_libraries(orchestrator_route_validation_test PRIVATE bluesky_planning)

add_executable(orchestrator_weather_test
    orchestrator/algorithm_orchestrator_weather_test.cpp
)
target_link_libraries(orchestrator_weather_test PRIVATE bluesky_planning)

add_executable(orchestrator_determinism_test
    orchestrator/algorithm_orchestrator_determinism_test.cpp
)
target_link_libraries(orchestrator_determinism_test PRIVATE bluesky_planning)

add_executable(orchestrator_objective_test
    orchestrator/algorithm_orchestrator_objective_test.cpp
)
target_link_libraries(orchestrator_objective_test PRIVATE bluesky_planning)

add_executable(orchestrator_rejection_reason_test
    orchestrator/algorithm_orchestrator_rejection_reason_test.cpp
)
target_link_libraries(orchestrator_rejection_reason_test PRIVATE bluesky_planning)

add_executable(multi_uav_conflict_test
    multi_uav_conflict_test.cpp
)
target_link_libraries(multi_uav_conflict_test PRIVATE bluesky_planning)

add_executable(multi_uav_sequencing_test
    multi_uav_sequencing_test.cpp
)
target_link_libraries(multi_uav_sequencing_test PRIVATE bluesky_planning)

add_executable(multi_uav_conflict_resolution_test
    multi_uav_conflict_resolution_test.cpp
)
target_link_libraries(multi_uav_conflict_resolution_test PRIVATE bluesky_planning)

add_executable(candidate_comparison_test
    candidate_comparison_test.cpp
)
target_link_libraries(candidate_comparison_test PRIVATE bluesky_planning)

add_executable(selected_route_set_test selected_route_set_test.cpp)
target_link_libraries(selected_route_set_test PRIVATE bluesky_planning)

add_executable(flight_profile_test flight_profile_test.cpp)
target_link_libraries(flight_profile_test PRIVATE bluesky_planning)

add_executable(vehicle_mission_compiler_test vehicle_mission_compiler_test.cpp)
target_link_libraries(vehicle_mission_compiler_test PRIVATE bluesky_planning)

add_executable(final_planning_integrity_test final_planning_integrity_test.cpp)
target_link_libraries(final_planning_integrity_test PRIVATE bluesky_planning)

add_executable(multi_uav_zonal_planning_test multi_uav_zonal_planning_test.cpp)
target_link_libraries(multi_uav_zonal_planning_test PRIVATE bluesky_planning)

add_executable(zonal_route_graph_test zonal_route_graph_test.cpp)
target_link_libraries(zonal_route_graph_test PRIVATE bluesky_planning)

add_executable(variable_speed_profile_test variable_speed_profile_test.cpp)
target_link_libraries(variable_speed_profile_test PRIVATE bluesky_planning)

add_executable(wind_performance_trajectory_test
    wind_performance_trajectory_test.cpp
)
target_link_libraries(wind_performance_trajectory_test PRIVATE bluesky_planning)

add_executable(route_constraint_validator_test
    route_constraint_validator_test.cpp
)
target_link_libraries(route_constraint_validator_test PRIVATE bluesky_planning)

add_executable(notam_prohibited_zone_validator_test
    notam_prohibited_zone_validator_test.cpp
)
target_link_libraries(notam_prohibited_zone_validator_test PRIVATE bluesky_planning)

add_executable(mission_lifecycle_owner_test mission_lifecycle_owner_test.cpp)
target_link_libraries(mission_lifecycle_owner_test PRIVATE bluesky_planning)
target_compile_options(mission_lifecycle_owner_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME mission_lifecycle_owner_contract COMMAND mission_lifecycle_owner_test)

add_executable(authorization_readiness_gate_test
    authorization_readiness_gate_test.cpp
    authorization_readiness_gate.cpp
)
target_link_libraries(authorization_readiness_gate_test PRIVATE bluesky_planning)

add_executable(constrained_planning_graph_test constrained_planning_graph_test.cpp)
target_link_libraries(constrained_planning_graph_test PRIVATE bluesky_planning)

add_executable(constrained_open_space_test constrained_open_space_test.cpp)
target_link_libraries(constrained_open_space_test PRIVATE bluesky_planning)

add_executable(route_model_contract_test
    model/route_model_contract_test.cpp
)
target_link_libraries(route_model_contract_test PRIVATE bluesky_planning)

add_executable(manual_route_candidate_builder_test
    manual_route_candidate_builder_test.cpp
)
target_link_libraries(manual_route_candidate_builder_test PRIVATE bluesky_planning)

add_executable(manual_route_candidate_assessment_test
    manual_route_candidate_assessment_test.cpp
)
target_link_libraries(manual_route_candidate_assessment_test PRIVATE bluesky_planning)

add_executable(mission_model_contract_test
    model/mission_model_contract_test.cpp
)
target_link_libraries(mission_model_contract_test PRIVATE bluesky_planning)

add_executable(mission_lifecycle_test
    mission_lifecycle_test.cpp
    mission_lifecycle_route_adapter.hpp
    mission_lifecycle_notam_adapter.hpp
    mission_lifecycle_vehicle_adapter.hpp
    mission_lifecycle_weather_adapter.hpp
)
target_link_libraries(mission_lifecycle_test PRIVATE bluesky_planning)

add_executable(mission_lifecycle_terrain_adapter_test
    mission_lifecycle_terrain_adapter_test.cpp
    mission_lifecycle_terrain_adapter.hpp
)
target_link_libraries(mission_lifecycle_terrain_adapter_test PRIVATE bluesky_planning)

add_executable(terrain_profile_validator_test terrain_profile_validator_test.cpp)
target_link_libraries(terrain_profile_validator_test PRIVATE bluesky_planning)
target_compile_options(terrain_profile_validator_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME terrain_profile_validator_contract COMMAND terrain_profile_validator_test)
set_tests_properties(terrain_profile_validator_contract
    PROPERTIES LABELS "planning;terrain;dem" TIMEOUT 30)
add_test(NAME mission_lifecycle_terrain_adapter_contract
    COMMAND mission_lifecycle_terrain_adapter_test)
set_tests_properties(mission_lifecycle_terrain_adapter_contract
    PROPERTIES LABELS "planning;lifecycle;terrain" TIMEOUT 30)

add_executable(mission_lifecycle_validation_adapters_test
    mission_lifecycle_validation_adapters_test.cpp
    mission_lifecycle_trajectory_geometry_adapter.hpp
    mission_lifecycle_mt01_quality_adapter.hpp
    mission_lifecycle_regulatory_adapter.hpp
)
target_link_libraries(mission_lifecycle_validation_adapters_test PRIVATE bluesky_planning)
add_test(NAME mission_lifecycle_validation_adapters_contract
    COMMAND mission_lifecycle_validation_adapters_test)
set_tests_properties(mission_lifecycle_validation_adapters_contract
    PROPERTIES LABELS "planning;lifecycle;readiness" TIMEOUT 30)

add_executable(mission_lifecycle_validation_coordinator_test
    mission_lifecycle_validation_coordinator_test.cpp
    mission_lifecycle_validation_coordinator.hpp
)
target_link_libraries(mission_lifecycle_validation_coordinator_test PRIVATE bluesky_planning)
add_test(NAME mission_lifecycle_validation_coordinator_contract
    COMMAND mission_lifecycle_validation_coordinator_test)
set_tests_properties(mission_lifecycle_validation_coordinator_contract
    PROPERTIES LABELS "planning;lifecycle;readiness" TIMEOUT 30)

add_executable(vehicle_equipment_capability_contract_test
    model/vehicle_equipment_capability_contract_test.cpp
)
target_link_libraries(vehicle_equipment_capability_contract_test PRIVATE bluesky_planning)

add_executable(vehicle_capability_profile_resolver_test
    vehicle_capability_profile_resolver_test.cpp
)
target_link_libraries(vehicle_capability_profile_resolver_test PRIVATE bluesky_planning)
add_test(NAME vehicle_capability_profile_resolver_contract
    COMMAND vehicle_capability_profile_resolver_test)

add_executable(vehicle_motion_model_test vehicle_motion_model_test.cpp)
target_link_libraries(vehicle_motion_model_test PRIVATE bluesky_planning)

add_executable(flight_safety_constraints_test flight_safety_constraints_test.cpp)
target_link_libraries(flight_safety_constraints_test PRIVATE bluesky_planning)

add_executable(universal_adapter_contract_test
    adapter/universal_adapter_contract_test.cpp
)
target_link_libraries(universal_adapter_contract_test PRIVATE bluesky_planning)

add_executable(universal_adapter_registry_test
    adapter/universal_adapter_registry_test.cpp
)
target_link_libraries(universal_adapter_registry_test PRIVATE bluesky_planning)

add_executable(adapter_service_resolver_test
    adapter/adapter_service_resolver_test.cpp
)
target_link_libraries(adapter_service_resolver_test PRIVATE bluesky_planning)

add_executable(command_authority_gate_contract_stub_test
    command_authority_gate_contract_stub_test.cpp
)
target_link_libraries(command_authority_gate_contract_stub_test PRIVATE bluesky_planning)

add_executable(command_lifecycle_contract_stub_test
    command_lifecycle_contract_stub_test.cpp
)
target_link_libraries(command_lifecycle_contract_stub_test PRIVATE bluesky_planning)

add_executable(command_lifecycle_runtime_test
    command_lifecycle_runtime_test.cpp
)
target_link_libraries(command_lifecycle_runtime_test PRIVATE bluesky_planning)

add_executable(mission_compiler_test
    compiler/mission_compiler_test.cpp
)
target_link_libraries(mission_compiler_test PRIVATE bluesky_planning)

add_executable(mission_compiler_multi_test
    compiler/mission_compiler_multi_test.cpp
)
target_link_libraries(mission_compiler_multi_test PRIVATE bluesky_planning)

add_executable(mission_transfer_runtime_test
    mission_transfer_runtime_test.cpp
    ../AUTOPILOT_ADAPTER/core/autopilot_adapter_baseline.cpp
)
target_link_libraries(mission_transfer_runtime_test PRIVATE bluesky_planning)

add_executable(parameter_configuration_runtime_test
    parameter_configuration_runtime_test.cpp
    ../AUTOPILOT_ADAPTER/core/autopilot_adapter_baseline.cpp
)
target_link_libraries(parameter_configuration_runtime_test PRIVATE bluesky_planning)

add_executable(capability_execution_integration_test
    capability_execution_integration_test.cpp
    ../AUTOPILOT_ADAPTER/core/autopilot_adapter_baseline.cpp
    ../OPERATIONS/core/capability_admission_boundary.cpp
    ../OPERATIONS/core/capability_compatibility_gate.cpp
    ../OPERATIONS/core/device_capability_runtime.cpp
)
target_link_libraries(capability_execution_integration_test PRIVATE bluesky_planning)

    add_test(NAME dubins_turn_connector_test COMMAND dubins_turn_connector_test)
    add_test(NAME coverage_path_planner_test COMMAND coverage_path_planner_test)
    add_test(NAME mt01_mapping_pipeline_test COMMAND mt01_mapping_pipeline_test)
    add_test(NAME mt01_kinematic_geometry_builder_test COMMAND mt01_kinematic_geometry_builder_test)
    add_test(NAME mt01_weather_performance_adapter_test COMMAND mt01_weather_performance_adapter_test)
    add_test(NAME astar_dijkstra_benchmark COMMAND astar_dijkstra_benchmark)
    add_test(NAME orchestrator_integration_test COMMAND orchestrator_integration_test)
    add_test(NAME orchestrator_route_validation_test COMMAND orchestrator_route_validation_test)
    add_test(NAME orchestrator_weather_test COMMAND orchestrator_weather_test)
    add_test(NAME orchestrator_determinism_test COMMAND orchestrator_determinism_test)
    add_test(NAME orchestrator_objective_test COMMAND orchestrator_objective_test)
    add_test(NAME orchestrator_rejection_reason_test COMMAND orchestrator_rejection_reason_test)
    add_test(NAME multi_uav_conflict_test COMMAND multi_uav_conflict_test)
    add_test(NAME multi_uav_sequencing_test COMMAND multi_uav_sequencing_test)
    add_test(NAME multi_uav_conflict_resolution_test COMMAND multi_uav_conflict_resolution_test)
    add_test(NAME candidate_comparison_test COMMAND candidate_comparison_test)
    add_test(NAME selected_route_set_test COMMAND selected_route_set_test)
    add_test(NAME flight_profile_test COMMAND flight_profile_test)
    add_test(NAME vehicle_mission_compiler_test COMMAND vehicle_mission_compiler_test)
    add_test(NAME final_planning_integrity_test COMMAND final_planning_integrity_test)
    add_test(NAME multi_uav_zonal_planning_test COMMAND multi_uav_zonal_planning_test)
    add_test(NAME zonal_route_graph_test COMMAND zonal_route_graph_test)
    add_test(NAME wind_performance_trajectory_test COMMAND wind_performance_trajectory_test)
    add_test(NAME variable_speed_profile_test COMMAND variable_speed_profile_test)
    add_test(NAME route_constraint_validator_test COMMAND route_constraint_validator_test)
    add_test(NAME notam_prohibited_zone_validator_test COMMAND notam_prohibited_zone_validator_test)
    add_test(NAME authorization_readiness_gate_test COMMAND authorization_readiness_gate_test)
    add_test(NAME constrained_open_space_test COMMAND constrained_open_space_test)
    add_test(NAME constrained_planning_graph_test COMMAND constrained_planning_graph_test)
    add_test(NAME route_model_contract_test COMMAND route_model_contract_test)
    add_test(NAME manual_route_candidate_builder_test COMMAND manual_route_candidate_builder_test)
    add_test(NAME manual_route_candidate_assessment_test COMMAND manual_route_candidate_assessment_test)
    add_test(NAME mission_model_contract_test COMMAND mission_model_contract_test)
    add_test(NAME mission_lifecycle_test COMMAND mission_lifecycle_test)
    add_test(NAME vehicle_equipment_capability_contract_test COMMAND vehicle_equipment_capability_contract_test)
    add_test(NAME vehicle_motion_model_test COMMAND vehicle_motion_model_test)
    add_test(NAME flight_safety_constraints_test COMMAND flight_safety_constraints_test)
    add_test(NAME universal_adapter_contract_test COMMAND universal_adapter_contract_test)
    add_test(NAME universal_adapter_registry_test COMMAND universal_adapter_registry_test)
    add_test(NAME adapter_service_resolver_test COMMAND adapter_service_resolver_test)
    add_test(NAME command_authority_gate_contract_stub_test COMMAND command_authority_gate_contract_stub_test)
    add_test(NAME command_lifecycle_contract_stub_test COMMAND command_lifecycle_contract_stub_test)
    add_test(NAME command_lifecycle_runtime_test COMMAND command_lifecycle_runtime_test)
    add_test(NAME mission_compiler_test COMMAND mission_compiler_test)
    add_test(NAME mission_compiler_multi_test COMMAND mission_compiler_multi_test)
    add_test(NAME mission_transfer_runtime_test COMMAND mission_transfer_runtime_test)
    add_test(NAME parameter_configuration_runtime_test COMMAND parameter_configuration_runtime_test)
    add_test(NAME capability_execution_integration_test COMMAND capability_execution_integration_test)

add_executable(weather_applicability_policy_test
    ../WEATHER/tests/weather_applicability_policy_test.cpp
)
target_link_libraries(weather_applicability_policy_test PRIVATE bluesky_planning)
target_compile_options(weather_applicability_policy_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME weather_applicability_policy_contract COMMAND weather_applicability_policy_test)

add_executable(gfs_forecast_planner_test
    ../WEATHER/tests/gfs_forecast_planner_test.cpp
)
target_link_libraries(gfs_forecast_planner_test PRIVATE bluesky_planning)
target_compile_options(gfs_forecast_planner_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME gfs_forecast_planner_contract COMMAND gfs_forecast_planner_test)

add_executable(weather_engine_test
    ../WEATHER/tests/weather_engine_test.cpp
)
target_link_libraries(weather_engine_test PRIVATE bluesky_planning)
target_compile_options(weather_engine_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
    add_test(NAME weather_engine_contract_test COMMAND weather_engine_test)

add_executable(weather_camera_sampling_test
    weather_camera_sampling_test.cpp
)
target_link_libraries(weather_camera_sampling_test PRIVATE bluesky_planning)
target_compile_options(weather_camera_sampling_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME weather_camera_sampling_test COMMAND weather_camera_sampling_test)

add_executable(weather_candidate_reranking_integration_test
    weather_candidate_reranking_integration_test.cpp
)
target_link_libraries(weather_candidate_reranking_integration_test PRIVATE bluesky_planning)
target_compile_options(weather_candidate_reranking_integration_test PRIVATE
    "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
    "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
)
add_test(NAME weather_candidate_reranking_integration_test
    COMMAND weather_candidate_reranking_integration_test)

if(BLUESKY_ENABLE_ECCODES)
    add_executable(grib2_decoder_contract_test
        ../WEATHER/tests/grib2_decoder_contract_test.cpp
    )
    target_link_libraries(grib2_decoder_contract_test PRIVATE bluesky_planning)
    target_compile_options(grib2_decoder_contract_test PRIVATE
        "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
        "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
    )
    add_test(NAME grib2_decoder_contract_test COMMAND grib2_decoder_contract_test)
endif()

# JournalService validation test
add_executable(journal_service_test
    ../COMMON/journal/journal_service_test.cpp
    ../COMMON/journal/journal_service.cpp
    ../COMMON/journal/journal_store_memory.cpp
)
target_include_directories(journal_service_test PRIVATE ../COMMON/journal)
target_compile_features(journal_service_test PRIVATE cxx_std_20)
    add_test(NAME journal_service_test COMMAND journal_service_test)


# Keep assert-based regression checks enabled in Release CI builds, where CMake
# otherwise defines NDEBUG. This covers planning tests and benchmark assertions.
get_property(BLUESKY_PLANNING_TARGETS DIRECTORY PROPERTY BUILDSYSTEM_TARGETS)
foreach(BLUESKY_TARGET IN LISTS BLUESKY_PLANNING_TARGETS)
    if(BLUESKY_TARGET MATCHES "(_test|_benchmark)$")
        target_compile_options(${BLUESKY_TARGET} PRIVATE
            "$<$<CXX_COMPILER_ID:GNU,Clang>:-UNDEBUG>"
            "$<$<CXX_COMPILER_ID:MSVC>:/UNDEBUG>"
        )
    endif()
endforeach()

endif() 
