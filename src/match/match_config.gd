class_name MatchConfig
extends Resource
## Flow values for a match. Edit balance/rules/match.tres to change them.

@export var runner_head_start_duration := 60.0 ## Seconds the Runners prepare before the Hunter spawns.
@export var min_players := 2 ## Players needed (host included) before a match can start.
@export var wins_per_skin := 2 ## Wins that unlock the next skin (SkinProgress).
@export var result_screen_seconds := 30.0 ## Online: the result screen returns everybody to the lobby after this time.
