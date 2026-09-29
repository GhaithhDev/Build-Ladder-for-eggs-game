-- When the client asks the player to favourite the game (FavoritePromptController).
-- At most once per session, and never while a panel is open, an egg is carried or
-- a UFO abduction is running.
local FavoritePromptConfig = {}

-- Seconds after the tutorial's last step before asking, so the confetti and the
-- "Tutorial is complete!" toast get their moment first.
FavoritePromptConfig.TutorialCompleteDelay = 2

-- Minutes into a session (for a player who has finished the tutorial) to ask.
FavoritePromptConfig.SessionMinutes = 15

-- Seconds between checks while waiting for the player to be free to see it.
FavoritePromptConfig.BusyRetryInterval = 3

return FavoritePromptConfig
