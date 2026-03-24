#include "..\script_component.hpp"
FIX_LINE_NUMBERS()

// A3AE_fnc_HAC_Escort - Humanitarian Aid Convoy Escort/Protection Mission
if (!isServer and hasInterface) exitWith {};

diag_log "A3AE: [HAC_Escort] Starting mission script...";
systemChat "A3AE: Humanitarian Aid Convoy Escort mission starting...";

// 1. Determine Route
private _hqPos = markerPos "Synd_HQ";
private _potentialDestinations = citiesX select { (markerPos _x) distance _hqPos > 1000 };

if (_potentialDestinations isEqualTo []) exitWith {
    diag_log "A3AE: [HAC_Escort] ERROR: No suitable destinations found.";
    systemChat "A3AE: No suitable destinations found for HAC Escort.";
};

private _destinationMarker = selectRandom _potentialDestinations;
private _destinationPos = markerPos _destinationMarker;
private _destinationName = [_destinationMarker] call A3A_fnc_localizar;

diag_log format ["A3AE: [HAC_Escort] Destination: %1 at %2", _destinationName, _destinationPos];
systemChat format ["A3AE: Destination selected: %1", _destinationName];

// 2. Initialize Task ID
private _taskId = "HAC" + str A3A_taskCount;
A3A_taskCount = A3A_taskCount + 1;
publicVariable "A3A_taskCount";

// 3. Spawn Convoy Assets
private _convoyVehicles = [];
private _convoyGroup = createGroup civilian;
private _vehicleTypes = ["C_Van_02_medevac_F", "C_Truck_02_transport_F", "C_Truck_02_transport_F"];

{
    private _spawnPos = _hqPos findEmptyPosition [10, 50, _x];
    if (_spawnPos isEqualTo []) then { _spawnPos = _hqPos; };
    
    private _veh = createVehicle [_x, _spawnPos, [], 0, "NONE"];
    _convoyVehicles pushBack _veh;
    
    private _driver = _convoyGroup createUnit ["C_Man_1", _spawnPos, [], 0, "NONE"];
    _driver moveInDriver _veh;
    
    _veh addItemCargoGlobal ["FirstAidKit", 10];
    _veh addItemCargoGlobal ["Medikit", 2];
    
    [_veh] call A3A_fnc_civInit;
    diag_log format ["A3AE: [HAC_Escort] Spawned vehicle: %1", _x];
} forEach _vehicleTypes;

// 4. Convoy Movement Logic
private _route = [_hqPos, _destinationPos] call A3A_fnc_findPath;
if (_route isEqualTo []) then { _route = [_hqPos, _destinationPos]; };

{
    [_x, _route, _convoyVehicles, 40, true] spawn A3A_fnc_vehicleConvoyTravel;
} forEach _convoyVehicles;

diag_log "A3AE: [HAC_Escort] Convoy is moving.";

// 5. Create Task
private _taskTitle = "Humanitarian Aid Convoy";
private _taskDescription = format ["Escort a humanitarian aid convoy from HQ to %1. Ensure the supplies reach the civilians safely.", _destinationName];

[
    [teamPlayer, civilian],
    _taskId,
    [_taskDescription, _taskTitle, _destinationMarker],
    _destinationPos,
    "CREATED",
    5,
    true,
    "Move",
    true
] call BIS_fnc_taskCreate;

// 6. Success and Failure Monitoring
diag_log "A3AE: [HAC_Escort] Monitoring start.";
waitUntil {
    sleep 5;
    private _anyReached = _convoyVehicles any { (_x distance _destinationPos) < 100 };
    // Correct way to check 'all': count those that match the condition
    private _aliveCount = { alive _x } count _convoyVehicles;
    private _allDestroyed = (_aliveCount == 0);
    
    if (_anyReached or _allDestroyed) exitWith { true };
    false
};

if (_convoyVehicles any { (_x distance _destinationPos) < 100 }) then {
    diag_log "A3AE: [HAC_Escort] SUCCESS: Convoy reached destination.";
    [_taskId, "HAC", "SUCCEEDED"] call A3A_fnc_taskSetState;
    [0, 500] remoteExec ["A3A_fnc_resourcesFIA", 2];
    [20, theBoss] call A3A_fnc_playerScoreAdd;
    { [10, _x] call A3A_fnc_playerScoreAdd; } forEach (allPlayers select { (_x distance _destinationPos) < 1000 });
    systemChat "A3AE: Humanitarian Aid mission successful!";
} else {
    diag_log "A3AE: [HAC_Escort] FAILURE: Convoy destroyed.";
    [_taskId, "HAC", "FAILED"] call A3A_fnc_taskSetState;
    [-10, theBoss] call A3A_fnc_playerScoreAdd;
    systemChat "A3AE: Humanitarian Aid mission failed - all vehicles destroyed.";
};

// 7. Cleanup
sleep 60;
diag_log "A3AE: [HAC_Escort] Cleaning up mission assets.";
{ deleteVehicle _x } forEach _convoyVehicles;
{ deleteVehicle _x } forEach (units _convoyGroup);
deleteGroup _convoyGroup;

[_taskId, "HAC", 1200] spawn A3A_fnc_taskDelete;
