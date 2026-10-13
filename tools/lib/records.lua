-- A list of strings in one file, for a driver handed a whole batch at once (`lua51.js`'s
-- `runLuaDriverRecords` writes and reads the other side). Each string is its byte length, a newline,
-- then the bytes: a separator would have to be something no snippet body can hold, and a length
-- needs no such promise.

local records = {};

function records.decode(s)
    local out = {};
    local i = 1;
    while (i <= #s) do
        local nl = assert(s:find("\n", i, true), "record without a length");
        local n = assert(tonumber(s:sub(i, nl - 1)), "record length is not a number");
        out[#out + 1] = s:sub(nl + 1, nl + n);
        i = nl + n + 1;
    end
    return out;
end

function records.encode(list)
    local parts = {};
    for k = 1, #list do
        parts[k] = #list[k] .. "\n" .. list[k];
    end
    return table.concat(parts);
end

return records;
