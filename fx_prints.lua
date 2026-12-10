-- The Forensics Pack's ONLY contact with the Inventory's fingerprint record. The Inventory keeps every item's prints
-- (the last 3 who took it, with the time), and itself uses a print tool: a tool whose inventory.tools.<id>.prints is
-- "show" (dust: the card with the names) or "wipe" (bleach), in the hands on an item lying in the world or dragged
-- onto an item in the inventory screen; it spends the tool's uses and draws the card. Every key name of that API is in
-- this file, nowhere else. (Agreed in Roostry #fingerprint-mod, 2026-12-10; the Inventory's MODDING.md is the reference.)

-- make tool id a print tool: "show" or "wipe" (every machine)
function FxPrintTool(id, what)
	SetString("inventory.tools." .. id .. ".prints", what)
end

-- (host) no prints from player p while on is true (Disposable Gloves); synced, so the wearer's screen can tell
function FxSetNoPrints(p, on)
	SetBool("inventory.noprints." .. p, on == true, true)
end

-- (host) how many uses of tool id player p has spent so far (goes up by one per dusting / spray)
function FxUses(p, id)
	return GetInt("inventory.shots." .. p .. "." .. id)
end
