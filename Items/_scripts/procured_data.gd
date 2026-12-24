class_name ProcuredData
extends Resource
## A Procured part: one of a kind, made by hand. One file per part in res://Items/procured/. It is
## its base part (slot, look, sockets) with its own name, colour and stats, exactly as written here:
## nothing is rolled. Only bosses drop them (MonsterGrade.procured_chance), from min_depth on.

@export var id: StringName
@export var display_name := ""  # shown alone, no prefix or suffix ("Grunch's Iron Grid Girdle")
@export var part: PartData  # what it is: its slot, sheets and sockets
@export var color := Color(1, 1, 1, 0)  # its tint; transparent = its own metal
@export var icon: Texture2D  # its own picture in slots and on its card, untinted; empty = its base part's
@export var stats: Dictionary[AffixData, float] = {}  # each affix at this exact value, as the affix reads
                                                       # it (a percent affix: 0.15 = 15%)
@export var min_depth := 1  # dropped no shallower than this
@export_multiline var about := ""  # a line under its stats
@export var can_change := false  # dice, pearls and paint may change it
@export var can_copy := false  # an Echostone may copy it
