-- Gahshomar in the Walker launcher (Omarchy and others): your events and the occasions by
-- name, and a date in either calendar. A menu of Elephant, Walker's data provider, which runs
-- GetEntries for every query. See linux/README.md for how to turn it on.
Name = "gahshomar"
NamePretty = "Gahshomar"
Description = "Events, occasions and Persian dates"
Icon = "org.gahshomar.Gahshomar"
Action = "gahshomar open %VALUE%"
SearchPriority = { "keywords" }
Cache = false

function GetEntries(query)
    local quoted = "'" .. (query or ""):gsub("'", "'\\''") .. "'"
    local pipe = io.popen("gahshomar search --walker -- " .. quoted)
    if not pipe then
        return {}
    end
    local answer = pipe:read("*a")
    pipe:close()
    return jsonDecode(answer) or {}
end
