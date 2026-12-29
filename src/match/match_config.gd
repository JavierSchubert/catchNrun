class_name MatchConfig
extends Resource
## Flow values for a match. Edit balance/rules/match.tres to change them.

@export var runner_head_start_duration := 60.0 ## Seconds the Runners prepare before the Hunter spawns.
@export var min_players := 2 ## Players needed (host included) before a match can start.
@export var wins_per_skin := 2 ## Wins that unlock the next skin (SkinProgress).
@export var result_screen_seconds := 30.0 ## Online: the result screen returns everybody to the lobby after this time.
## A Runner hears a heartbeat while a Hunter is this close (px), faster the closer; 0 = never.
## It also works through the fog: a warning that the Hunter is near, not where.
@export var heartbeat_range := 900.0
## Infection: a caught Runner comes back after this many seconds as a Catcher on the Hunter's side
## (balance/units/catcher.tres); his base falls apart meanwhile. Off: he watches the rest.
@export var infection := true
@export var infection_seconds := 8.0
@export var catcher_return_seconds := 15.0 ## A Catcher shot down by a Tower gets up again after this time.
