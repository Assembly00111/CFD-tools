function varargout = airfoil_converter(files, format, outDir, span, overwrite)
% AIRFOIL_CONVERTER  Convert airfoils between .dat, .txt, .csv and .obj.
%
%   airfoil_converter                       opens the converter window
%   airfoil_converter(files, format)        converts without the window
%   airfoil_converter(files, format, outDir, span, overwrite)
%
%   files     - file name or cell array of file names
%   format    - 'dat', 'txt', 'csv' or 'obj'
%   outDir    - output folder ('' = same folder as each input, default)
%   span      - z-extent of .obj output (default 1)
%   overwrite - replace existing output files (default false)
%
%   status = airfoil_converter(...) returns one result line per input file.
%
% Reads  : Selig and Lednicer text files (with or without the point-count
%          line), CSV, and z-extruded .obj files as written by csvtoobj.m.
% Writes : one contour, TE -> upper -> LE -> lower -> TE. Coordinates are not
%          scaled or rotated. OBJ files hold 6 decimals, text files 7.
%
% Requires MATLAB R2020b+ (window only). No toolboxes needed.

    if nargin == 0
        fig = converterWindow();
        if nargout > 0, varargout{1} = fig; end
        return;
    end
    if nargin < 2, error('Give an output format: dat, txt, csv or obj.'); end
    if nargin < 3, outDir = ''; end
    if nargin < 4 || isempty(span), span = 1; end
    if nargin < 5, overwrite = false; end

    status = convertFiles(cellstr(files), format, char(outDir), span, overwrite);
    if nargout > 0
        varargout{1} = status;
    else
        fprintf('%s\n', status{:});
    end
end

%% ========================== Window ==========================

function fig = converterWindow()
    fig = uifigure('Name', 'Airfoil Converter', 'Position', [200 200 760 560]);
    g = uigridlayout(fig, [8 4]);
    g.RowHeight   = {'fit', '1x', 'fit', 'fit', 'fit', 'fit', 'fit', '0.7x'};
    g.ColumnWidth = {120, '1x', 90, 90};

    lbl = uilabel(g, 'Text', 'Files to convert (.dat, .txt, .csv, .obj)', 'FontWeight', 'bold');
    lbl.Layout.Row = 1; lbl.Layout.Column = [1 2];
    b = uibutton(g, 'Text', 'Add...', 'ButtonPushedFcn', @addFiles);
    b.Layout.Row = 1; b.Layout.Column = 3;
    b = uibutton(g, 'Text', 'Remove', 'Tag', 'removeButton', 'ButtonPushedFcn', @removeFiles);
    b.Layout.Row = 1; b.Layout.Column = 4;

    list = uilistbox(g, 'Items', {}, 'Multiselect', 'on', 'Tag', 'files');
    list.Layout.Row = 2; list.Layout.Column = [1 4];

    lbl = uilabel(g, 'Text', 'Convert to');
    lbl.Layout.Row = 3; lbl.Layout.Column = 1;
    fmt = uidropdown(g, 'Items', {'.obj', '.dat', '.txt', '.csv'}, 'Tag', 'format', ...
        'ValueChangedFcn', @(~, ~) formatChanged());
    fmt.Layout.Row = 3; fmt.Layout.Column = 2;

    lbl = uilabel(g, 'Text', 'Span (.obj only)');
    lbl.Layout.Row = 4; lbl.Layout.Column = 1;
    spanField = uieditfield(g, 'numeric', 'Value', 1, 'Limits', [0 Inf], ...
        'LowerLimitInclusive', 'off', 'UpperLimitInclusive', 'off', 'Tag', 'span');
    spanField.Layout.Row = 4; spanField.Layout.Column = 2;

    lbl = uilabel(g, 'Text', 'Output folder');
    lbl.Layout.Row = 5; lbl.Layout.Column = 1;
    folder = uieditfield(g, 'Placeholder', 'Same folder as each input file', 'Tag', 'folder');
    folder.Layout.Row = 5; folder.Layout.Column = [2 3];
    b = uibutton(g, 'Text', 'Browse...', 'ButtonPushedFcn', @browseFolder);
    b.Layout.Row = 5; b.Layout.Column = 4;

    over = uicheckbox(g, 'Text', 'Overwrite existing files', 'Tag', 'overwrite');
    over.Layout.Row = 6; over.Layout.Column = [1 2];
    b = uibutton(g, 'Text', 'Convert', 'FontWeight', 'bold', 'Tag', 'convert', ...
        'ButtonPushedFcn', @convertClicked);
    b.Layout.Row = 6; b.Layout.Column = [3 4];

    lbl = uilabel(g, 'Text', 'Results', 'FontWeight', 'bold');
    lbl.Layout.Row = 7; lbl.Layout.Column = [1 4];
    results = uitextarea(g, 'Editable', 'off', 'Tag', 'results');
    results.Layout.Row = 8; results.Layout.Column = [1 4];

    lastDir = pwd;

    function addFiles(~, ~)
        [names, p] = uigetfile( ...
            {'*.dat;*.txt;*.csv;*.obj', 'Airfoil files (*.dat, *.txt, *.csv, *.obj)'}, ...
            'Select airfoil file(s)', lastDir, 'MultiSelect', 'on');
        figure(fig);                    % file dialogs can leave the window behind
        if isequal(names, 0), return; end
        lastDir = p;
        list.Items = unique([list.Items, fullfile(p, cellstr(names))], 'stable');
    end

    function removeFiles(~, ~)
        if isempty(list.Items), return; end
        list.Items = setdiff(list.Items, list.Value, 'stable');
    end

    function browseFolder(~, ~)
        p = uigetdir(lastDir, 'Select output folder');
        figure(fig);
        if ~isequal(p, 0), folder.Value = p; end
    end

    function formatChanged()
        spanField.Enable = strcmp(fmt.Value, '.obj');
    end

    function convertClicked(btn, ~)
        if isempty(list.Items)
            results.Value = {'Add at least one file first.'};
            return;
        end
        btn.Enable = 'off';
        restore = onCleanup(@() set(btn, 'Enable', 'on'));
        results.Value = {'Converting...'};
        drawnow;
        try
            results.Value = convertFiles(list.Items, fmt.Value, ...
                strtrim(folder.Value), spanField.Value, over.Value);
        catch err
            results.Value = {['FAILED: ' err.message]};
        end
    end
end

%% ======================== Conversion ========================

function status = convertFiles(files, format, outDir, span, overwrite)
% Convert each file; a bad file is reported and does not stop the others.
    format = lower(strrep(char(format), '.', ''));
    if ~any(strcmp(format, {'dat', 'txt', 'csv', 'obj'}))
        error('Unknown output format "%s". Use dat, txt, csv or obj.', format);
    end
    if ~isempty(outDir) && ~isfolder(outDir)
        error('Output folder does not exist: %s', outDir);
    end

    status = cell(numel(files), 1);
    written = {};
    for k = 1:numel(files)
        [inDir, base, ext] = fileparts(files{k});
        target = outDir;
        if isempty(target), target = inDir; end
        outFile = fullfile(target, [base '.' format]);
        label = [base ext];
        try
            if any(strcmpi(outFile, written))
                error('another file in this batch already wrote %s', outFile);
            elseif isfile(outFile) && isSameFile(files{k}, outFile)
                error('output would replace the input file itself');
            elseif isfile(outFile) && ~overwrite
                status{k} = sprintf('SKIPPED  %s: %s already exists', label, outFile);
                continue;
            end
            [xy, name, note] = readAirfoil(files{k});
            writeAirfoil(outFile, xy, name, format, span);
            written{end + 1} = outFile; %#ok<AGROW>
            status{k} = sprintf('OK  %s -> %s (%d points)%s', label, outFile, size(xy, 1), note);
        catch err
            status{k} = sprintf('FAILED  %s: %s', label, err.message);
        end
    end
end

function same = isSameFile(a, b)
    [~, ia] = fileattrib(a);
    [~, ib] = fileattrib(b);
    same = isstruct(ia) && isstruct(ib) && strcmpi(ia.Name, ib.Name);
end

%% ========================= Reading ==========================

function [xy, name, note] = readAirfoil(fileName)
% Return the contour in Selig order, the airfoil name and a note for the user.
    [~, base, ext] = fileparts(fileName);
    note = '';
    if strcmpi(ext, '.obj')
        [xy, name, note] = readObj(fileName);
    else
        [xy, name] = readText(fileName);
    end
    if isempty(name), name = base; end
    if size(xy, 1) < 5, error('fewer than 5 coordinate points found'); end

    % Two blocks, both LE -> TE: contour jumps from the TE back to its start
    extent = max(max(xy) - min(xy));
    [jump, j] = max(vecnorm(diff(xy), 2, 2));
    if jump > 0.5 * extent && norm(xy(j + 1, :) - xy(1, :)) < 0.05 * extent
        xy = joinSurfaces(xy(1:j, :), xy(j + 1:end, :));
    end

    % Anything still this long is bad source data; convert it, but say so
    extent = max(max(xy) - min(xy));
    [jump, j] = max(vecnorm(diff(xy), 2, 2));
    if jump > 0.5 * extent
        note = sprintf('%s - WARNING: large gap between (%g, %g) and (%g, %g), check the source file', ...
            note, xy(j, :), xy(j + 1, :));
    end

    % Upper surface first = counter-clockwise = positive signed area
    nxt = circshift(xy, -1);
    if sum(xy(:, 1) .* nxt(:, 2) - nxt(:, 1) .* xy(:, 2)) < 0
        xy = flipud(xy);
    end

    % OBJ outlines do not repeat a sharp TE point. Put it back if the closing
    % gap runs along the chord (a gap across the chord is a blunt TE).
    if strcmpi(ext, '.obj')
        gap = xy(1, :) - xy(end, :);
        [~, iLE] = max(vecnorm(xy - xy(1, :), 2, 2));
        chord = xy(1, :) - xy(iLE, :);
        if abs(dot(gap, chord)) > 0.2 * norm(gap) * norm(chord)
            xy(end + 1, :) = xy(1, :);
        end
    end
end

function xy = joinSurfaces(upper, lower)
% Two LE -> TE surfaces to one loop, without repeating a shared LE point.
    if norm(upper(1, :) - lower(1, :)) < 1e-10
        lower(1, :) = [];
    end
    xy = [flipud(upper); lower];
end

function [xy, name] = readText(fileName)
    lines = regexp(fileread(fileName), '\r\n|\n|\r', 'split');
    name = '';
    xy = zeros(0, 2);
    for i = 1:numel(lines)
        ln = strtrim(regexprep(lines{i}, '[,;\t]', ' '));
        if isempty(ln), continue; end
        vals = sscanf(ln, '%f');
        % Lines containing letters (other than exponents) are names, not data
        if numel(vals) >= 2 && isempty(regexp(ln, '[a-df-zA-DF-Z]', 'once'))
            xy(end + 1, :) = vals(1:2).'; %#ok<AGROW>
        elseif isempty(name) && isempty(xy)
            name = ln;
        end
    end
    % Column headers such as "x,y" are not names
    if any(strcmpi(regexprep(name, '\s+', ' '), {'x y', 'x/c y/c', 'x z'}))
        name = '';
    end

    % Lednicer: "nUpper nLower" line, then both surfaces LE -> TE
    if ~isempty(xy) && all(xy(1, :) > 1) && all(xy(1, :) == round(xy(1, :)))
        nU = xy(1, 1);
        nL = xy(1, 2);
        if size(xy, 1) ~= 1 + nU + nL
            error('header says %d + %d points but %d were found', nU, nL, size(xy, 1) - 1);
        end
        xy = joinSurfaces(xy(2:1 + nU, :), xy(2 + nU:end, :));
    end
end

function [xy, name, note] = readObj(fileName)
% One z-layer of an airfoil extruded along z, vertices in contour order.
    txt = fileread(fileName);
    note = '';
    [~, name] = fileparts(fileName);
    objName = regexp(txt, '^o[ \t]+(\S+)', 'tokens', 'once', 'lineanchors');
    if ~isempty(objName) && ~strcmp(objName{1}, name)
        name = sprintf('%s (%s)', objName{1}, name);
    end

    v = regexp(txt, '^v[ \t]+(\S+)[ \t]+(\S+)[ \t]+(\S+)', 'tokens', 'lineanchors');
    if isempty(v), error('no vertices found'); end
    V = str2double(vertcat(v{:}));
    zMid = (min(V(:, 3)) + max(V(:, 3))) / 2;
    xy    = V(V(:, 3) < zMid, 1:2);
    other = V(V(:, 3) > zMid, 1:2);
    if size(xy, 1) < 5 || ~isequal(size(xy), size(other)) || ...
            max(abs(xy(:) - other(:))) > 1e-5 || numel(unique(V(:, 3))) ~= 2
        error('not a z-extruded airfoil with two matching layers of at least 5 points');
    end

    % Older csvtoobj.m versions wrote the Lednicer count line as a vertex
    rest = xy(2:end, :);
    if norm(xy(1, :) - mean(rest)) > 5 * max(max(rest) - min(rest))
        note = sprintf(' - NOTE: dropped stray first vertex (%g, %g)', xy(1, 1), xy(1, 2));
        xy = rest;
    end
end

%% ========================= Writing ==========================

function writeAirfoil(outFile, xy, name, format, span)
    if strcmp(format, 'obj')
        txt = objText(outFile, xy, span);
    elseif strcmp(format, 'csv')
        txt = ['x,y' newline sprintf('%.7f,%.7f\n', xy.')];
    else
        % A name made only of digits would be read back as coordinates
        if isempty(regexp(name, '[a-df-zA-DF-Z]', 'once'))
            name = ['Airfoil ' name];
        end
        txt = [name newline sprintf('%10.7f %10.7f\n', xy.')];
    end

    fid = fopen(outFile, 'w');
    if fid < 0, error('cannot write %s', outFile); end
    closeFile = onCleanup(@() fclose(fid));
    fwrite(fid, txt, 'char');
end

function txt = objText(outFile, xy, span)
% Same layout as csvtoobj.m: two z-layers, two triangles per side panel.
    if ~(isscalar(span) && isfinite(span) && span > 0)
        error('span must be a positive number');
    end
    % Points that coincide at the 6 decimals written would give empty faces
    r = round(xy, 6);
    xy(all(r == circshift(r, -1), 2), :) = [];

    n = size(xy, 1);
    V = zeros(2 * n, 3);
    V(1:2:end, :) = [xy, repmat(-span / 2, n, 1)];
    V(2:2:end, :) = [xy, repmat( span / 2, n, 1)];
    a = (1:2:2 * n).';
    c = circshift(a, -1);
    F = zeros(2 * n, 3);
    F(1:2:end, :) = [a, a + 1, c];
    F(2:2:end, :) = [a + 1, c, c + 1];

    [~, oname] = fileparts(outFile);
    stamp = char(datetime('now', 'Format', 'yyyy-MM-dd''T''HH:mm:ss'));
    txt = [sprintf('# Wavefront OBJ file written %s\no %s\n\n', stamp, oname), ...
        sprintf('# points\t: %d\n# faces \t: %d\n\n', 2 * n, 2 * n), ...
        sprintf('# <points count="%d">\n', 2 * n), sprintf('v %f %f %f\n', V.'), ...
        sprintf('# </points>\n\n# <faces count="%d">\n', 2 * n), ...
        sprintf('f %d %d %d\n', F.'), sprintf('# </faces>\n')];
end
