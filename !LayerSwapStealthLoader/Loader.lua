-- LayerSwap Stealth Loader
--
-- LayerSwap 1.14.72 wraps C_ChatInfo.SendAddonMessage when it loads, and from then on only LayerSwap's own messages go
-- out under its prefix. This folder's name starts with "!", so the game loads it before LayerSwap, and it keeps the
-- client's own function for LayerSwap Stealth to send its swap requests with. It does nothing else.

if type(C_ChatInfo) == "table" and type(C_ChatInfo.SendAddonMessage) == "function" then
  LayerSwapStealth_Send = C_ChatInfo.SendAddonMessage
end
