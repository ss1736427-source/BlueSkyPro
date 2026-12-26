#pragma once

#include "coverage_path_planner.hpp"
#include "mt01_kinematic_geometry_builder.hpp"
#include "mt01_route_candidate_builder.hpp"
#include "notam_geometry_adapter.hpp"
#include "model/flight_safety_constraints.hpp"
#include "model/mission_model.hpp"
#include "mt01_task_execution_event_adapter.hpp"
#include "variable_speed_profile.hpp"

#include <string>
#include <vector>

namespace bluesky::planning {

enum class Mt01PipelineStatus {
    NeedsInput,
    CoverageCandidateAvailable
};

struct Mt01MappingRequest {
    Mission mission;
    CoverageCameraModel camera;
    std::vector<std::vector<GeoPoint>> exclusion_areas; // Additional operator-defined exclusions.
    NotamSnapshot notam_snapshot;
    std::int64_t planned_mission_start_epoch_s{0};
    std::int64_t planned_mission_end_epoch_s{0};
    double notam_safety_buffer_m{0.0};
    double minimum_altitude_agl_m{0.0};
    double maximum_altitude_agl_m{0.0};
    double cruise_speed_mps{0.0};
    double line_angle_deg{0.0};
    // Optional mission-space upper bound for turn radius. Zero preserves the
    // aircraft reference-speed geometry; positive values activate a validated
    // air-relative turn-speed recommendation.
    double requested_max_turn_radius_m{0.0};
    std::string requested_turn_radius_source_reference;
    double fixed_wing_clean_stall_speed_mps{0.0};
    std::string fixed_wing_stall_speed_source_reference;
    std::string fixed_wing_stall_speed_reference;
    double fixed_wing_stall_margin_factor{0.0};
    // Required when turn-speed selection differs from coverage cruise speed.
    bool longitudinal_dynamics_validated{false};
    std::string longitudinal_dynamics_source;
    double maximum_acceleration_mps2{0.0};
    double maximum_deceleration_mps2{0.0};
    double initial_route_speed_mps{0.0};
    double final_route_speed_mps{0.0};
    VehicleMotionModel vehicle_motion_model;
    // Explicit, independently validated envelope; never inferred from motion estimates.
    FlightSafetyEnvelope flight_safety_envelope;
    Mt01RouteCandidateMetadata route_candidate_metadata;
    // Legacy waypoint-cost events are rejected for camera captures; exposures occur in motion.
    std::vector<Mt01TaskExecutionEvent> task_execution_events;
};

// This factory populates only the exact virtual fixture. Derived evidence
// never satisfies physical motion, flight safety or release gates.
bool configureMavic3ePreview(Mt01MappingRequest& request);

struct Mt01MappingPipelineResult {
    bool simulation_preview_available{false};
    Mt01PipelineStatus status{Mt01PipelineStatus::NeedsInput};
    bool coverage_candidate_available{false};
    bool flight_release_eligible{false};
    NotamGeometryAdapterResult notam_geometry;
    CoveragePlanResult coverage;
    bool kinematic_geometry_available{false};
    Mt01KinematicGeometryResult kinematic_geometry;
    double selected_connector_speed_mps{0.0};
    double minimum_safe_connector_speed_mps{0.0};
    double minimum_safe_coverage_speed_mps{0.0};
    bool turn_speed_constraint_applied{false};
    bool segment_dynamics_validated{false};
    FlightSafetyValidationResult flight_safety_validation;
    bool route_candidate_available{false};
    Mt01RouteCandidateResult route_candidate;
    SpeedProfileResult speed_profile;
    bool speed_profile_available{false};
    bool task_execution_events_applied{false};
    Mt01TaskExecutionEventValidation task_execution_event_validation;
    std::vector<std::string> findings;
};

// Joins the canonical mission aggregate to the existing 2D coverage generator.
// This stage produces a geometry candidate only. It never declares flight readiness.
class Mt01MappingPipeline {
public:
    static Mt01MappingPipelineResult calculate(const Mt01MappingRequest& request);
};

} // namespace bluesky::planning
