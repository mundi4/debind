local _, DebindPrivate = ...;
local Constants = DebindPrivate.Constants;

-- `string.format`, not the `format` global. The same one in the game, but this file is also run
-- by `tools/` under a shim that has no WoW globals -- and until a probe with a live form appeared
-- in a baked body, no call site here was ever reached from the tools to say so.
local format = string.format;

--- What a byte that is not code becomes in the mask `StripSnippetComments` returns: one no token or
--- parenthesis can be. A string may carry it raw (`%q` leaves it alone), but a string's bytes are
--- masked anyway, so it never stands in code.
local NOT_CODE = "\1";

local rep = string.rep;

--- Empties a body's line-leading comments, in one walk that also tells its code from its strings,
--- long strings and other comments.
---
--- Returns the emptied body and its **mask**: the same text with every byte that is not code turned
--- into `NOT_CODE` and every newline kept, so the two line up byte for byte. **A token found in the
--- mask is a token in code**, and a parenthesis counted in it is one outside every string. Tokens are
--- replaced in code only because a body carries data in its strings, and some of that data is the
--- user's: a computed switch's expression goes into a judgment body through `%q` (`JudgeLoop.lua`).
---
--- **Line-leading comments only**: every comment in these bodies starts its line. A line is one only
--- if it *begins* in code, as opposed to inside a long string or long comment opened on an earlier
--- line; a line of long-string content that happens to open with `--` is data, and emptying it
--- corrupts the body silently. The line itself stays, emptied. Dropping it would shift every line
--- after it, and the line numbers a snippet reports on error are the only handle there is for
--- locating a fault inside one.
---
--- Comments go **before** substitution can see them, which keeps two hazards from existing at all: a
--- comment mentioning a token would otherwise be substituted, and a replacement longer than one line
--- would otherwise spill out of the comment it landed in and become code.
---
--- `-- [[` is an ordinary comment by Lua's rule, since a long bracket only opens one when it follows
--- `--` immediately. An unterminated short string gives up at the newline rather than swallowing the
--- rest of the body. **A backslash before a newline carries a short string onto a new line**, and the
--- line it starts begins inside that string: `%q` writes every newline that way.
local function StripSnippetComments(str)
	local text, mask = {}, {};
	local n = #str;
	local textFrom, codeFrom = 1, 1;
	local lineStart, lineInCode = 1, true;
	local i = 1;

	local function notCode(a, b)
		mask[#mask + 1] = str:sub(codeFrom, a - 1);
		local seg = str:sub(a, b);
		-- Looked for plainly first: an unanchored `.*\n` retries from every byte of a segment with
		-- no newline, and a long one-line string costs the square of its length.
		if (seg:find("\n", 1, true)) then
			mask[#mask + 1] = (seg:gsub("[^\n]", NOT_CODE));
			lineStart, lineInCode = a + seg:match("^.*\n()") - 1, false;
		else
			mask[#mask + 1] = rep(NOT_CODE, #seg);
		end
		codeFrom = b + 1;
		return b + 1;
	end

	--- The current line, up to `b`, is a comment: empty it, newline kept.
	local function emptyLine(b)
		text[#text + 1] = str:sub(textFrom, lineStart - 1);
		mask[#mask + 1] = str:sub(codeFrom, lineStart - 1);
		textFrom, codeFrom = b + 1, b + 1;
		return b + 1;
	end

	--- Where a long bracket ends, searching from just past its opener. An unclosed one runs to the
	--- end, which is what the game would see too.
	local function longBracketEnd(from, eqs)
		local close = "]" .. eqs .. "]";
		local ce = str:find(close, from, true);
		return ce and (ce + #close - 1) or n;
	end

	while (true) do
		-- Straight to the next byte that can change anything; most of a body is plain code.
		local p = str:find("[\n%-%[\"']", i);
		if (not p) then
			break;
		end
		local c = str:sub(p, p);

		if (c == "\n") then
			lineStart, lineInCode = p + 1, true;
			i = p + 1;

		elseif (c == "-") then
			if (str:sub(p + 1, p + 1) == "-") then
				local leading = lineInCode and str:match("^[ \t]*()", lineStart) == p;
				local eqs = str:match("^%[(=*)%[", p + 2);
				if (eqs) then
					-- Emptying the line would take the `--[[` and leave the comment it opened, and a
					-- stray `]]`, behind as code.
					assert(not leading,
						"long-bracket comment starting a snippet line - write it as plain `--` lines");
					i = notCode(p, longBracketEnd(p + #eqs + 4, eqs));
				else
					-- To end of line. The newline itself is left for the next round so the line
					-- after a comment is still marked as starting in code.
					local eol = (str:find("\n", p, true) or (n + 1)) - 1;
					i = leading and emptyLine(eol) or notCode(p, eol);
				end
			else
				i = p + 1;
			end

		elseif (c == "[") then
			local eqs = str:match("^%[(=*)%[", p);
			if (eqs) then
				i = notCode(p, longBracketEnd(p + #eqs + 2, eqs));
			else
				i = p + 1;
			end

		else
			local stops = (c == '"') and "[\\\n\"]" or "[\\\n']";
			local j, stop = p + 1, n;
			while (true) do
				local q = str:find(stops, j);
				if (not q) then
					break;
				end
				local d = str:sub(q, q);
				if (d == "\\") then
					j = q + 2;
				elseif (d == "\n") then
					stop = q - 1;
					break;
				else
					stop = q;
					break;
				end
			end
			i = notCode(p, stop);
		end
	end

	text[#text + 1] = str:sub(textFrom);
	mask[#mask + 1] = str:sub(codeFrom);
	return table.concat(text), table.concat(mask);
end

--- What each `PROBE.<name>(...)` becomes in a shipped build.
---
--- The point of writing them as probes at all is that they are **the plain call and nothing
--- else** once baked. A body carrying `PROBE.UnitExists(unit)` produces the same bytes as one
--- that always said `UnitExists(unit)`; `tools/snippet-golden.txt` is what holds that to it.
---
--- A name mapping to `false` disappears entirely, which is how a probe that only exists to report
--- something outward costs a real user nothing at all -- not a check that fails, not a table
--- lookup that misses. Only the newlines its arguments spanned stay, so later lines keep their
--- numbers.
DebindPrivate.SNIPPET_PROBES_LIVE = {
	UnitExists = "UnitExists(%s)",
	PlayerCanAssist = "PlayerCanAssist(%s)",
	PlayerCanAttack = "PlayerCanAttack(%s)",
	PlayerIsChanneling = "PlayerIsChanneling(%s)",
	SecureCmdOptionParse = "SecureCmdOptionParse(%s)",
	-- A unit's conditional at the press. Its own name because the kit holds a unit's words by the
	-- `unit` local beside it, which a state's expression has no counterpart for.
	ParseUnit = "SecureCmdOptionParse(%s)",
	FindSpellBookSlotBySpellID = "FindSpellBookSlotBySpellID(%s)",
	-- A cast key held at the press. The kit cannot hold a key, and this is its only way to run
	-- the branch that reads one in the real restricted environment.
	IsModifiedClick = "IsModifiedClick(%s)",

	-- Reporting only. Nothing is computed from them, so there is nothing to keep.
	Winner = false,
	--- **The unit the press settled on**, which only the press knows: `@hover` and the custom
	--- aliases are worked out there, and where it lands afterwards differs by route -- the cast
	--- frame for a wrapped button, the clicked frame's bare `unit` for every other. A test that
	--- reads one of those two reads the wrong one half the time.
	Unit = false,

	-- Injection only. The click path measures its own axes now, and a test that wants to say
	-- "you are in combat" has to reach the value between the measurement and the comparison --
	-- writing into `States` does not hold, because the click measures again rather than reading
	-- it. Absent here, so a real user's snippet has no table to miss and no branch to fail.
	MockState = false,
	-- The same for a unit's group cell, which no single group can produce on demand. A unit's life
	-- is parsed and is held through `ParseUnit` instead.
	MockUnitGroup = false,
	-- Checking only: a beat the watch let pass, measured again (`JudgeWatchCheck`).
	WatchCheck = false,
};

--- The next token of `word` in `mask` at or after `at`: its start, the end of its name, and the
--- name.
---
--- **`PROBE` and `CONSTANTS` are reserved for the tokens.** The word anywhere else in code is
--- refused: reached through `:`, indexed, declared, or written as the tail of a longer name or after
--- a `.` that is not `..`. Passing it over would ship it unreplaced, a nil global at press time and
--- one key quietly dead. A longer name that only contains the word (`PROBES`, or `MYPROBE` with no
--- `.` after it) is not the word.
---
--- The tools bake every body, including those the game hands over raw, so the words are reserved in
--- all of them; no body has a use for them besides the tokens.
---
--- Messages are built only on failure, here and in `substitute`: the judgment bodies are baked on
--- every rebuild, one token per column.
local function nextToken(str, mask, word, at)
	local s = mask:find(word, at, true);
	while (s) do
		local e = s + #word - 1;
		local before = (s > 1) and mask:sub(s - 1, s - 1) or "";
		local after = mask:sub(e + 1, e + 1);
		local tail = before:find("^[%w_]") ~= nil;
		if (after:find("^[%w_]") or (tail and after ~= ".")) then
			s = mask:find(word, e + 1, true);
		else
			local name = mask:match("^%.([_A-Za-z0-9]+)", e + 1);
			if (not name or tail or before == ":" or (before == "." and mask:sub(s - 2, s - 2) ~= ".")) then
				error("PROBE and CONSTANTS are reserved for bake tokens: " .. str:sub(math.max(1, s - 12), e + 1));
			end
			return s, e + 1 + #name, name;
		end
	end
end

--- Replaces the `PROBE.<name>(args)` tokens with `probes`' forms and, given `constants`, the
--- `CONSTANTS.<name>` ones with their values, wherever `mask` says the token is code. Without
--- `constants` those tokens are still found and checked, and left as they are.
---
--- A probe's arguments run to its own closing parenthesis, counted in the mask, so a parenthesis
--- inside a string argument is not one and a call can be an argument. Arguments holding a token
--- are substituted in turn before they go into the form. A probe token left without its arguments
--- is refused here rather than compiled into a snippet that fails somewhere else.
local function substitute(str, mask, probes, constants)
	local out = {};
	local from = 1;
	local ps, pe, pname = nextToken(str, mask, "PROBE", 1);
	local cs, ce, cname = nextToken(str, mask, "CONSTANTS", 1);

	while (ps or cs) do
		if (ps and (not cs or ps < cs)) then
			local args = mask:match("^%b()", pe + 1);
			if (not args) then
				error("PROBE.<name> must be followed directly by its argument list: " .. str:sub(ps, pe + 1));
			end
			local close = pe + #args;
			local form = probes[pname];
			if (form == nil) then
				error("unknown probe: " .. pname);
			end
			out[#out + 1] = str:sub(from, ps - 1);
			-- Substituted even for a form that drops them: a typo inside has to fail the bake that
			-- ships, not only the one the kit makes with probes on.
			local inner = str:sub(pe + 2, close - 1);
			local innerMask = mask:sub(pe + 2, close - 1);
			if (innerMask:find("PROBE", 1, true) or innerMask:find("CONSTANTS", 1, true)) then
				inner = substitute(inner, innerMask, probes, constants);
			end
			if (form) then
				out[#out + 1] = format(form, inner);
			else
				-- Gone, but the lines its arguments took stay, so every later line keeps its number.
				out[#out + 1] = (str:sub(pe + 2, close - 1):gsub("[^\n]", ""));
			end
			from = close + 1;
		elseif (constants) then
			local value = constants[cname];
			assert(value ~= nil, cname);
			out[#out + 1] = str:sub(from, cs - 1);
			out[#out + 1] = (type(value) == "string") and format("%q", value) or tostring(value);
			from = ce + 1;
		else
			-- Checked and left in place; the text it sits in is copied whole later.
			cs, ce, cname = nextToken(str, mask, "CONSTANTS", ce + 1);
		end

		-- A probe's arguments can hold the next token of either kind; both were taken with it.
		if (ps and ps < from) then
			ps, pe, pname = nextToken(str, mask, "PROBE", from);
		end
		if (cs and cs < from) then
			cs, ce, cname = nextToken(str, mask, "CONSTANTS", from);
		end
	end

	out[#out + 1] = str:sub(from);
	return table.concat(out);
end

--- The bake itself, `probes` and `constants` handed in. `constants` nil leaves `CONSTANTS.*` as it
--- is.
---
--- Exposed for `tools/lib/bake.lua`, whose `live-batch` mode is what `tools/check-snippets.js` and
--- `tools/update-goldens.js` read: every body with the live probe table and `Constants` left out.
--- A second copy of these rules in JavaScript could drift, and a drifted one would be guarding
--- something other than what gets baked.
local function bake(str, probes, constants)
	local stripped, mask = StripSnippetComments(str);
	return substitute(stripped, mask, probes, constants);
end

DebindPrivate.BakeSnippetForTools = bake;

-- Raw bodies kept alongside the thing that installs them, so a body can be baked again later.
--
-- Bodies are baked while this addon loads, which is before anything that might want a probe
-- turned on has loaded at all -- a dependency loads after what it depends on, and there is no
-- ordering that puts it first. So the choice cannot be made once at bake time; the bodies have to
-- remain re-bakeable.
--
-- That is also the strongest form of the switch. Turning probes off is not "read an empty table"
-- but a rebuild with the live table, which produces the bytes a real user runs -- the same test
-- can be run against code that has no probes in it at all.
local rebakeable = {};

--- Bakes each body and hands them all to `install`, keeping them so it can be done again.
---
--- Takes several because `SecureHandlerWrapScript` has two -- a pre and a post -- and both are
--- snippets. `install` receives the baked texts in order. Everything a rebake needs is captured
--- in that closure, so the registry does not need to know what kind of destination it is: an
--- attribute, a wrapped script, or something that does not exist yet.
function DebindPrivate.InstallSnippet(install, ...)
	local bodies = { ... };
	rebakeable[#rebakeable + 1] = { install = install, bodies = bodies };

	local baked = {};
	for i = 1, #bodies do
		baked[i] = DebindPrivate.BakeSnippet(bodies[i]);
	end
	install(unpack(baked));
end

--- Bakes every registered body again with whatever table is current.
---
--- Out of combat only, which costs nothing: the environment this exists to drive is one where the
--- client is never actually in combat.
function DebindPrivate.RebakeSnippets()
	if (InCombatLockdown()) then
		return false, "in combat";
	end

	for i = 1, #rebakeable do
		local entry = rebakeable[i];
		local baked = {};
		for j = 1, #entry.bodies do
			baked[j] = DebindPrivate.BakeSnippet(entry.bodies[j]);
		end
		entry.install(unpack(baked));
	end

	return true;
end

--- Snippet bodies are strings, so anything the restricted environment cannot reach has to be
--- folded in before the body is handed to `SetAttribute`. This is where that folding lives.
---
--- It sits here rather than in `SecureBindings.lua` because the rebuild generates snippet text too
--- (`JudgeLoop.lua`), and both have to fold the same way from the same table.
---
--- **Returns exactly one value**, because it is called in argument position. A second one goes to
--- the next parameter: `SecureHandlerWrapScript(f, script, header, preBody, postBody)` takes it as
--- `postBody` and raises "Invalid post-handler body", and that error **aborts the rest of the file**
--- -- every attribute below it goes undefined while the game carries on, so the symptom surfaces
--- somewhere else entirely (`FrameRegistry`'s OnEnter wrap).
function DebindPrivate.BakeSnippet(str)
	local probes = (DebindPrivate.SnippetProbes and DebindPrivate.SnippetProbes.expand)
		or DebindPrivate.SNIPPET_PROBES_LIVE;
	return bake(str, probes, Constants);
end
