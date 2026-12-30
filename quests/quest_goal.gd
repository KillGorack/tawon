@tool
class_name QuestGoal
extends Resource
## What a quest asks for. Each kind of goal is a script that extends this one (KillGoal, CollectGoal). `got` is what the
## player has done of it so far, kept and saved by Quests: a name -> how many.

## "Kill 10 Spiders"
func text() -> String:
	return ""

## "Spiders 4 / 10"
func progress_text(_got: Dictionary) -> String:
	return ""

func is_done(_got: Dictionary) -> bool:
	return false

## Whether killing this monster counts
func counts_kill(_monster: Monster) -> bool:
	return false

## What there is to collect
func finds() -> Array[QuestFind]:
	return []
