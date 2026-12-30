-- The 27 actions of `rewriting-evaluate-issues.md` §4, in the shape a profile stores them.
--
-- **One table for two specs.** `issue_spec` reads the issue columns and `keymap_spec` the record
-- counts, and a row spelled out twice is a row that can drift into two different actions.
--
-- Each row's `action()` returns a fresh table: the binding caches are keyed by the action, so a
-- table handed to one case must not carry what the last one derived.

return function(Constants)
    local HELP = { reaction = Constants.REACTION_HELP };
    local HARM = { reaction = Constants.REACTION_HARM };

    local function copy(value)
        if (type(value) ~= "table") then
            return value;
        end
        local out = {};
        for k, v in pairs(value) do
            out[k] = copy(v);
        end
        return out;
    end

    --- **Every row says what its Hover Cast is**, because the usual target is the default and the
    --- rows are read by two specs: a row left blank would be one nobody can tell from a row meant to
    --- be at the usual target.
    local HOVER = { hoverCast = "cast" };
    local USUAL = {};
    --- **Nothing on the plain presses**, which takes the held ones with it (`which-action-a-key-
    --- runs.md` S1). These two rows were every press turned off while Hover Cast had an off.
    local ALL_OFF = {
        normalCast = false,
        hoverCast = "skip",
    };
    local CAST_KEYS_OFF = { selfCast = false, focusCast = false };

    --- `units` and `groups` go under `conditions`; `options` is the settings screen. A row that says
    --- nothing about Casting gets Hover Cast on, which is the shape most of these rows were written
    --- against.
    local function row(n, label, fields)
        fields.n, fields.label = n, label;
        fields.casting = fields.casting or HOVER;
        fields.action = function()
            local conditions;
            if (fields.units or fields.groups) then
                conditions = { units = copy(fields.units), groups = fields.groups };
            end
            -- `USUAL` is stored as no table at all, the way the menu stores it.
            local casting;
            if (next(fields.casting) ~= nil) then
                casting = copy(fields.casting);
            end
            if (fields.type == Constants.INVALID) then
                return {
                    type = Constants.INVALID, formerly = { type = Constants.MACRO, value = 4 },
                    key = fields.key or "F1", seq = 1, casting = casting, conditions = conditions,
                };
            end
            return {
                type = Constants.SPELL, value = 585, key = fields.key or "F1", seq = 1,
                unit = fields.unit, casting = casting, conditions = conditions,
            };
        end
        return fields;
    end

    return {
        row(1, "\"@\" reaction 0", { units = { ["@"] = { reaction = 0 } } }),
        row(2, "\"@\" [friendly], target [hostile]", { units = { ["@"] = HELP, target = HARM } }),
        row(3, "2 with both cast keys off in the settings screen",
            { units = { ["@"] = HELP, target = HARM }, options = CAST_KEYS_OFF }),
        row(4, "target focus, \"@\" [friendly], focus [hostile]",
            { unit = "focus", units = { ["@"] = HELP, focus = HARM } }),
        row(5, "target row reaction 0", { units = { target = { reaction = 0 } } }),
        row(6, "target unitframe, \"@\" [there], unitframe [none]",
            { unit = "unitframe", units = { ["@"] = {}, unitframe = { exists = false } } }),
        row(7, "target unitframe, unitframe reaction 0",
            { unit = "unitframe", units = { unitframe = { reaction = 0 } } }),
        row(8, "tank [there], solo only", { units = { tank = {} }, groups = Constants.GROUP_NONE }),
        row(9, "target tank, \"@\" [there], solo only",
            { unit = "tank", units = { ["@"] = {} }, groups = Constants.GROUP_NONE }),
        row(10, "Hover Cast usual target, unitframe [hostile]",
            { casting = USUAL, units = { unitframe = HARM } }),
        row(11, "BUTTON3, \"@\" [friendly], unitframe [hostile]",
            { key = "BUTTON3", units = { ["@"] = HELP, unitframe = HARM } }),
        row(12, "BUTTON1, \"@\" [friendly], unitframe [hostile]",
            { key = "BUTTON1", units = { ["@"] = HELP, unitframe = HARM } }),
        row(13, "\"@\" [friendly], player [hostile]", { units = { ["@"] = HELP, player = HARM } }),
        row(14, "\"@\" [friendly], target, player, focus, unitframe all [hostile]",
            { units = { ["@"] = HELP, target = HARM, player = HARM, focus = HARM, unitframe = HARM } }),
        row(15, "\"@\" [none]", { units = { ["@"] = { exists = false } } }),
        row(16, "BUTTON3, target unitframe, \"@\" [there]",
            { key = "BUTTON3", unit = "unitframe", units = { ["@"] = {} } }),
        row(17, "Hover Cast skip, Normal Cast off", { casting = ALL_OFF }),
        row(18, "17 with \"@\" reaction 0", { casting = ALL_OFF, units = { ["@"] = { reaction = 0 } } }),
        row(19, "Hover Cast usual target, both cast keys off, unitframe [hostile]",
            { casting = USUAL, options = CAST_KEYS_OFF, units = { unitframe = HARM } }),
        -- The bare click answers `"cast"` whatever is stored, so [when there is none] on that unit
        -- is the one way to leave it with nothing (`HoverCastChoiceOf`).
        row(20, "BUTTON1, unitframe [none]",
            { key = "BUTTON1", casting = USUAL, units = { unitframe = { exists = false } } }),
        row(21, "Normal Cast off, \"@\" [friendly], target [hostile]",
            { casting = { normalCast = false, hoverCast = "cast" },
                units = { ["@"] = HELP, target = HARM } }),
        row(22, "focus group 0, target [there]", { units = { focus = { group = 0 }, target = {} } }),
        row(23, "unitframe role 0", { units = { unitframe = { role = 0 } } }),
        row(24, "unitframe role tank, solo only",
            { units = { unitframe = { role = Constants.ROLE_TANK } }, groups = Constants.GROUP_NONE }),
        -- **Nothing can run it, so it is `INVALID_ACTION` and left out**, its row along with it. This
        -- row was an unreadable unit row once; `SanitizeAction` takes those off at load, and what
        -- stays left out now is an action it turned `INVALID`.
        row(25, "invalid action, target [there]", { type = Constants.INVALID, units = { target = { exists = true } } }),
        row(26, "target row role 0", { units = { target = { role = 0 } } }),
        row(27, "\"@\" [none], target, player, focus [there]",
            { units = { ["@"] = { exists = false }, target = {}, player = {}, focus = {} } }),
    };
end
