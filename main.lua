#version 2
-- McPuppet Forensics Pack Vol 1: a Fingerprint Kit, Bleach and Disposable Gloves for the McPuppet Inventory System.
-- The pack is forensics.lua (fx_prints.lua: its keys of the Inventory's fingerprint record); this file only calls it.
#include "script/toolanimation.lua"
#include "fx_prints.lua"
#include "forensics.lua"

function server.init() FxServerInit() end
function server.tick(dt) FxServerTick(dt) end
function client.init() FxClientInit() end
function client.tick(dt) FxClientTick(dt) end
function client.draw() FxClientDraw() end
