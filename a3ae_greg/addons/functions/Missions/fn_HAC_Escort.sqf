#include "..\script_component.hpp"
FIX_LINE_NUMBERS()

// A3AE_fnc_HAC_Escort - Humanitarian Aid Convoy Escort/Protection Mission
// Logic for selecting route and initializing the task
if (!isServer and hasInterface) exitWith {};

systemChat "A3AE: Humanitarian Aid Convoy Escort mission starting...";

// 1. Determine Route
private _hqPos = markerPos "Synd_HQ";
// Select cities that are at least 1km away from the HQ
private _potentialDestinations = citiesX select { (markerPos _x) distance _hqPos > 1000 };

if (_potentialDestinations isEqualTo []) exitWith {
    systemChat "A3AE: No suitable destinations found for HAC Escort.";
};

private _destinationMarker = selectRandom _potentialDestinations;
private _destinationPos = markerPos _destinationMarker;
private _destinationName = [_destinationMarker] call A3A_fnc_localizar;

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
    
    // Create driver
    private _driver = _convoyGroup createUnit ["C_Man_1", _spawnPos, [], 0, "NONE"];
    _driver moveInDriver _veh;
    
    // Add some "supplies" to the vehicle cargo for flavor
    _veh addItemCargoGlobal ["FirstAidKit", 10];
    _veh addItemCargoGlobal ["Medikit", 2];
    
    [_veh] call A3A_fnc_civInit; // Initialize as civilian vehicle for Antistasi
} forEach _vehicleTypes;

// Store convoy data for the mission
missionNamespace setVariable [_taskId + "_vehicles", _convoyVehicles];
missionNamespace setVariable [_taskId + "_group", _convoyGroup];

// 4. Convoy Movement Logic
private _route = [_hqPos, _destinationPos] call A3A_fnc_findPath;

if (_route isEqualTo []) then {
    // Fallback if no path found - direct move
    _route = [_hqPos, _destinationPos];
};

{
    // Start travel for each vehicle in the convoy
    // [vehicle, route, convoy_array, max_speed, critical]
    [_x, _route, _convoyVehicles, 40, true] spawn A3A_fnc_vehicleConvoyTravel;
} forEach _convoyVehicles;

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
waitUntil {
    sleep 5;
    private _anyReached = _convoyVehicles anyWith { _x distance _destinationPos < 50 };
    private _allDestroyed = _convoyVehicles allWith { !alive _x };
    _anyReached or _allDestroyed
};

if (_convoyVehicles anyWith { _x distance _destinationPos < 50 }) then {
    // Success logic
    [_taskId, "HAC", "SUCCEEDED"] call A3A_fnc_taskSetState;
    [0, 500] remoteExec ["A3A_fnc_resourcesFIA", 2]; // Give some money to FIA
    [20, theBoss] call A3A_fnc_playerScoreAdd; // Give score to commander
    { [10, _x] call A3A_fnc_playerScoreAdd; } forEach (allPlayers select { _x distance _destinationPos < 1000 }); // Reward nearby players
    systemChat "A3AE: Humanitarian Aid mission successful!";
} else {
    // Failure logic
    [_taskId, "HAC", "FAILED"] call A3A_fnc_taskSetState;
    [-10, theBoss] call A3A_fnc_playerScoreAdd;
    systemChat "A3AE: Humanitarian Aid mission failed - all vehicles destroyed.";
};

// 7. Cleanup
sleep 60; // Wait a minute before cleaning up
{ deleteVehicle _x } forEach _convoyVehicles;
{ deleteVehicle _x } forEach (units _convoyGroup);
deleteGroup _convoyGroup;

[_taskId, "HAC", 1200] spawn A3A_fnc_taskDelete;
