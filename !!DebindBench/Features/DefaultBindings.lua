local _, Bench = ...;

--- One-off probe: `/debbench defaultbindings` loads the client's default key bindings and records
--- every bound key as `keys[key] = command`, under `Bench.Records("defaultBindings")`.
---
--- **Nothing is saved with `SaveBindings`**, so the loaded defaults last until the next reload or
--- logout and the developer's own bindings come back with them. Run `/reload` after it to be sure.
Bench.Saves("defaultBindings");

Bench.AddCommand("defaultbindings", "load the default key bindings and record key => command", function()
    LoadBindings(Enum.BindingSet.Default);

    local record = Bench.Records("defaultBindings");
    wipe(record);
    local keys = {};
    for i = 1, GetNumBindings() do
        local answer = { GetBinding(i) };
        for k = 3, #answer do
            keys[answer[k]] = answer[1];
        end
    end
    record.build = (select(4, GetBuildInfo()));
    record.keys = keys;

    local count = 0;
    for _ in pairs(keys) do
        count = count + 1;
    end
    Bench.Print(format("%d default keys recorded; /reload saves them to DebindBench_defaultBindings.", count));
end);
