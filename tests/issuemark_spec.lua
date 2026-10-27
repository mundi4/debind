-- What an issue does to its action (`Constants.BINDING_ISSUE_OUTCOMES`). No WoW client needed.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;

    local T = { passed = 0, failures = {} };

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    local function check(cond, msg)
        if (not cond) then
            error(msg or "assertion failed", 2);
        end
    end

    --- Every issue code. A table under the same prefix is skipped, its value not being a string.
    local function ForEachIssueCode(fn)
        local seen = 0;
        for name, code in pairs(Constants) do
            if (type(name) == "string" and name:match("^BINDING_ISSUE_")
                    and type(code) == "string") then
                seen = seen + 1;
                fn(name, code);
            end
        end
        check(seen > 0, "no issue code found - did the prefix change?");
    end

    -- A code added without a row falls to leaving the action out, which is safe, and nobody was asked
    -- whether that was meant.
    test("every code has an outcome written down", function()
        ForEachIssueCode(function(name, code)
            check(Constants.BINDING_ISSUE_OUTCOMES and Constants.BINDING_ISSUE_OUTCOMES[code] ~= nil,
                name .. " has no outcome");
        end);
    end);

    return T;
end
