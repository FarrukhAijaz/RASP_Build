classdef check_recorder < handle
    %CHECK_RECORDER Collects named check outcomes and their findings.
    properties (Access = private)
        ids = strings(0)
        titles = strings(0)
        failures = zeros(0, 1)
        warnCounts = zeros(0, 1)
        passes = zeros(0, 1)
        findings = struct('check', {}, 'severity', {}, 'location', {}, 'message', {})
    end
    methods
        function check(obj, id, title, ~)
            k = obj.index(id);
            obj.titles(k) = title;
        end
        function pass(obj, id)
            k = obj.index(id);
            obj.passes(k) = obj.passes(k) + 1;
        end
        function fail(obj, id, location, message)
            k = obj.index(id);
            obj.failures(k) = obj.failures(k) + 1;
            obj.add(id, "error", location, message);
        end
        function warn(obj, id, location, message)
            k = obj.index(id);
            obj.warnCounts(k) = obj.warnCounts(k) + 1;
            obj.add(id, "warning", location, message);
        end
        function [checks, findings] = summary(obj)
            checks = struct('id', {}, 'title', {}, 'outcome', {}, 'errors', {}, 'warnings', {});
            for k = 1:numel(obj.ids)
                outcome = "pass";
                if obj.failures(k) > 0
                    outcome = "fail";
                elseif obj.warnCounts(k) > 0
                    outcome = "warning";
                end
                checks(end + 1) = struct('id', obj.ids(k), 'title', obj.titles(k), 'outcome', outcome, ...
                    'errors', obj.failures(k), 'warnings', obj.warnCounts(k)); %#ok<AGROW>
            end
            findings = obj.findings;
            if isempty(findings)
                findings = struct('check', {}, 'severity', {}, 'location', {}, 'message', {});
            end
        end
    end
    methods (Access = private)
        function k = index(obj, id)
            k = find(obj.ids == id, 1);
            if isempty(k)
                obj.ids(end + 1) = id;
                obj.titles(end + 1) = "";
                obj.failures(end + 1, 1) = 0;
                obj.warnCounts(end + 1, 1) = 0;
                obj.passes(end + 1, 1) = 0;
                k = numel(obj.ids);
            end
        end
        function add(obj, id, severity, location, message)
            obj.findings(end + 1) = struct('check', string(id), 'severity', string(severity), ...
                'location', string(location), 'message', string(message));
        end
    end
end
