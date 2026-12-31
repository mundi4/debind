local _, DebindUI = ...;

-- Debind puts the door (Debind/UI.lua) on _G only while LoadAddOn runs (LoadUIAddOn in
-- Debind/Public.lua), so this file loads first and the frames' OnLoad can read it. DebindUI reaches
-- the core through that table and is never given anything else of it.
DebindUI.Core = assert(_G.DebindUIDoor, "DebindUI: loaded without the door Debind hands it");
