function problems = validate_autosar_entrypoints(summary, spec)
%VALIDATE_AUTOSAR_ENTRYPOINTS Check runnable C symbols and exact event targets.

problems = strings(0);
for kind = ["initialize", "periodic"]
    expected = string(spec.runnables.(kind));
    rows = summary.runnableSymbols(string({summary.runnableSymbols.name}) == expected);
    if ~isscalar(rows) || string(rows.symbol) ~= expected
        problems(end + 1) = "Expected one runnable " + expected + " with matching C symbol."; %#ok<AGROW>
        continue;
    end
    if kind == "initialize"
        events = summary.initEvents;
        eventSpec = spec.initEvent;
        category = "InitEvent";
    else
        events = summary.timingEvents;
        eventSpec = spec.timingEvent;
        category = "TimingEvent";
    end
    if string(eventSpec.triggers) ~= kind
        problems(end + 1) = category + " specification must trigger " + kind + "."; %#ok<AGROW>
    end
    if ~isscalar(events) || string(events.name) ~= string(eventSpec.name) ...
            || string(events.runnable) ~= string(rows.path)
        problems(end + 1) = "Expected one " + category + " " + string(eventSpec.name) ...
            + " referencing " + string(rows.path) + "."; %#ok<AGROW>
    elseif kind == "periodic" && (~isfinite(events.period) ...
            || abs(events.period - spec.timingEvent.periodSeconds) > 1e-9)
        problems(end + 1) = "TimingEvent period differs from the specification."; %#ok<AGROW>
    end
end
end
