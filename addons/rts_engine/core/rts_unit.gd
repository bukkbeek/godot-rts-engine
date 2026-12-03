class_name RTSUnit
extends RTSEntity
## Scene root for units. Pair with an [RTSUnitData].
##
## Movement, combat and gathering are added as components (see docs/design.md).


## Typed access to [member RTSEntity.data].
func get_unit_data() -> RTSUnitData:
	return data as RTSUnitData
