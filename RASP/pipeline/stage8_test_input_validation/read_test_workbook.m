function wb = read_test_workbook(file)
%READ_TEST_WORKBOOK Read every sheet of a test workbook as raw cell arrays.
%   wb.sheets(k) has fields name and grid (cell array from readcell).
%   Blank cells are returned as [] so callers do not depend on 'missing'.

sheetNames = string(sheetnames(file));
sheets = struct('name', {}, 'grid', {});
for k = 1:numel(sheetNames)
    grid = readcell(file, "Sheet", sheetNames(k));
    for i = 1:numel(grid)
        if isa(grid{i}, "missing")
            grid{i} = [];
        end
    end
    sheets(end + 1) = struct('name', sheetNames(k), 'grid', {grid}); %#ok<AGROW>
end
wb = struct('file', string(file), 'sheets', sheets);
end
