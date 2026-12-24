%% plot_airfoils.m
% Plot airfoil coordinate files (.dat / .txt / .csv / .obj) - single or multiple.
%
% Handles:
%   - Selig format    : name line, then x y running TE -> upper -> LE -> lower -> TE
%   - Lednicer format : name line, "nUpper nLower" line, upper LE->TE, then lower LE->TE
%   - Plain / CSV     : any delimiter (space, tab, comma, semicolon), optional header rows
%   - Upper-first or lower-first ordering
%   - Wavefront OBJ   : airfoil extruded along z, as written by csvtoobj.m
%                       (rotated files are plotted as they are, not derotated)
%
% Outputs:
%   Fig 1 - airfoil geometry overlay (true aspect ratio)
%   Fig 2 - thickness and camber distributions
%   Command window - max t/c, max camber and where they occur
%
% Requires MATLAB R2016b+ (local functions in scripts). No toolboxes needed.

clear; clc; close all;

%% ---------------- User options ----------------
normalizeChord = true;    % shift LE to x=0 and scale chord to 1
showPoints     = false;   % mark the raw coordinate points
plotCamber     = true;    % draw camber line on geometry plot
nInterp        = 200;     % points for thickness/camber interpolation (cosine spaced)
saveFigs       = false;   % save figures as PNG next to the first file
% -----------------------------------------------

%% Select files
[fNames, fPath] = uigetfile( ...
    {'*.dat;*.txt;*.csv;*.obj', 'Airfoil files (*.dat, *.txt, *.csv, *.obj)'; '*.*', 'All files'}, ...
    'Select airfoil coordinate file(s)', 'MultiSelect', 'on');
if isequal(fNames, 0)
    disp('No file selected.'); return;
end
if ischar(fNames), fNames = {fNames}; end
nFiles = numel(fNames);

%% Figures
cols = lines(max(nFiles, 1));

fig1 = figure('Name', 'Airfoil Geometry', 'Color', 'w');
ax1 = axes(fig1); hold(ax1, 'on'); grid(ax1, 'on'); box(ax1, 'on');

fig2 = figure('Name', 'Thickness & Camber', 'Color', 'w');
axT = subplot(2, 1, 1, 'Parent', fig2); hold(axT, 'on'); grid(axT, 'on'); box(axT, 'on');
axC = subplot(2, 1, 2, 'Parent', fig2); hold(axC, 'on'); grid(axC, 'on'); box(axC, 'on');

legendNames = {};
hGeo = gobjects(0);

fprintf('%-28s %8s %8s %10s %8s\n', 'Airfoil', 't/c max', '@ x/c', 'camber max', '@ x/c');
fprintf('%s\n', repmat('-', 1, 66));

%% Process each file
for k = 1:nFiles
    fullFile = fullfile(fPath, fNames{k});
    try
        [xy, name] = readAirfoil(fullFile);
    catch err
        warning('Skipping %s: %s', fNames{k}, err.message);
        continue;
    end

    if normalizeChord
        xy = normalizeAirfoil(xy);
    end

    c = cols(k, :);

    % Geometry
    h = plot(ax1, xy(:, 1), xy(:, 2), '-', 'Color', c, 'LineWidth', 1.5);
    if showPoints
        plot(ax1, xy(:, 1), xy(:, 2), '.', 'Color', c, 'MarkerSize', 8, ...
            'HandleVisibility', 'off');
    end
    hGeo(end + 1) = h; %#ok<SAGROW>
    legendNames{end + 1} = name; %#ok<SAGROW>

    % Thickness / camber
    try
        [xc, t, camber] = thicknessCamber(xy, nInterp);
        if plotCamber
            plot(ax1, xc, camber, '--', 'Color', c, 'LineWidth', 1, ...
                'HandleVisibility', 'off');
        end
        plot(axT, xc, t, '-', 'Color', c, 'LineWidth', 1.5);
        plot(axC, xc, camber, '-', 'Color', c, 'LineWidth', 1.5);

        chord = max(xy(:, 1)) - min(xy(:, 1));
        x0 = min(xy(:, 1));
        [tMax, iT] = max(t);
        [cMax, iC] = max(abs(camber));
        fprintf('%-28s %7.2f%% %8.3f %9.2f%% %8.3f\n', truncate(name, 28), ...
            100 * tMax / chord, (xc(iT) - x0) / chord, ...
            100 * sign(camber(iC)) * cMax / chord, (xc(iC) - x0) / chord);
    catch err
        warning('Thickness/camber failed for %s: %s', name, err.message);
    end
end

%% Formatting
axis(ax1, 'equal');
xlabel(ax1, 'x/c'); ylabel(ax1, 'y/c');
title(ax1, 'Airfoil Geometry');
if ~isempty(hGeo)
    legend(ax1, hGeo, legendNames, 'Interpreter', 'none', 'Location', 'best');
end

ylabel(axT, 't/c'); title(axT, 'Thickness Distribution');
legend(axT, legendNames, 'Interpreter', 'none', 'Location', 'best');
xlabel(axC, 'x/c'); ylabel(axC, 'Camber / c'); title(axC, 'Camber Line');
legend(axC, legendNames, 'Interpreter', 'none', 'Location', 'best');

if saveFigs
    exportgraphics(fig1, fullfile(fPath, 'airfoil_geometry.png'), 'Resolution', 300);
    exportgraphics(fig2, fullfile(fPath, 'airfoil_thickness_camber.png'), 'Resolution', 300);
    fprintf('\nFigures saved to %s\n', fPath);
end


%% ======================= Local functions =======================

function [xy, name] = readAirfoil(fileName)
% Read airfoil coordinates; returns Nx2 array in Selig order
% (TE -> upper -> LE -> lower -> TE) and the airfoil name.

    [~, baseName, ext] = fileparts(fileName);
    if strcmpi(ext, '.obj')
        [xy, name] = readObjAirfoil(fileName);
        return;
    end
    txt = fileread(fileName);
    lines = regexp(txt, '\r\n|\n|\r', 'split');

    name = '';
    data = [];
    for i = 1:numel(lines)
        ln = strtrim(lines{i});
        if isempty(ln), continue; end
        lnNum = regexprep(ln, '[,;\t]', ' ');
        vals = sscanf(lnNum, '%f')';
        % Line counts as numeric only if it parses fully into >= 2 numbers
        if numel(vals) >= 2 && isempty(regexp(lnNum, '[a-df-zA-DF-Z]', 'once'))
            data(end + 1, :) = vals(1:2); %#ok<AGROW>
        elseif isempty(name) && isempty(data)
            name = ln;      % first text line before data = airfoil name
        end
    end

    if size(data, 1) < 5
        error('Fewer than 5 coordinate points found.');
    end
    if isempty(name) || numel(name) < 2 || all(isstrprop(strrep(name, ',', ''), 'alpha') == 0)
        name = baseName;
    end
    % CSV headers like "x,y" are not useful names
    if any(strcmpi(strtrim(regexprep(name, '[,;\t]', ' ')), {'x y', 'x/c y/c', 'x z'}))
        name = baseName;
    end

    % ---- Lednicer detection: first row is point counts (both > 1, integers)
    first = data(1, :);
    if all(first > 1) && all(abs(first - round(first)) < 1e-9)
        nU = round(first(1)); nL = round(first(2));
        pts = data(2:end, :);
        if size(pts, 1) >= nU + nL
            upper = pts(1:nU, :);              % LE -> TE
            lower = pts(nU + 1:nU + nL, :);    % LE -> TE
            if norm(upper(1, :) - lower(1, :)) < 1e-10
                lower = lower(2:end, :);       % drop duplicated LE
            end
            xy = [flipud(upper); lower];
            return;
        end
        data = pts;   % counts didn't match - treat remainder as plain data
    end

    xy = data;

    % ---- Ensure Selig ordering (upper surface first)
    [~, iLE] = min(xy(:, 1));
    if iLE > 1 && iLE < size(xy, 1)
        meanFirst  = mean(xy(1:iLE, 2));
        meanSecond = mean(xy(iLE:end, 2));
        if meanFirst < meanSecond      % lower surface came first -> reverse
            xy = flipud(xy);
        end
    end
end

function [xy, name] = readObjAirfoil(fileName)
% Read the section of a z-extruded airfoil OBJ (two z-layers whose vertices
% follow the contour, as written by csvtoobj.m). Returns Selig order.

    [~, baseName] = fileparts(fileName);
    txt = fileread(fileName);

    name = baseName;
    objName = regexp(txt, '^o[ \t]+(\S+)', 'tokens', 'once', 'lineanchors');
    if ~isempty(objName) && ~strcmp(objName{1}, baseName)
        name = sprintf('%s (%s)', objName{1}, baseName);
    end

    vLines = regexp(txt, '^v[ \t]+(\S+)[ \t]+(\S+)[ \t]+(\S+)', 'tokens', 'lineanchors');
    if isempty(vLines), error('No vertices found.'); end
    V = str2double(vertcat(vLines{:}));

    % ---- Keep one z-layer; both must hold the same contour in the same order
    zMid = (min(V(:, 3)) + max(V(:, 3))) / 2;
    xy    = V(V(:, 3) < zMid, 1:2);
    other = V(V(:, 3) > zMid, 1:2);
    if size(xy, 1) < 5 || ~isequal(size(xy), size(other)) || ...
            max(abs(xy(:) - other(:))) > 1e-5 || numel(unique(V(:, 3))) ~= 2
        error('Not a z-extruded airfoil with two matching layers of at least 5 points.');
    end

    % ---- A Lednicer "nUpper nLower" line converted as if it were a point
    % leaves a first vertex far away from the airfoil (rotated with it, too)
    rest = xy(2:end, :);
    if norm(xy(1, :) - mean(rest)) > 5 * max(max(rest) - min(rest))
        warning('%s: ignoring stray first vertex (%g, %g); the mesh itself still contains it.', ...
            baseName, xy(1, 1), xy(1, 2));
        xy = rest;
    end

    % ---- Lednicer order: contour jumps from the TE back to the first point (LE)
    extent = max(max(xy) - min(xy));
    [jump, j] = max(vecnorm(diff(xy), 2, 2));
    if jump > 0.5 * extent && norm(xy(j + 1, :) - xy(1, :)) < 0.05 * extent
        lower = xy(j + 1:end, :);
        if norm(lower(1, :) - xy(1, :)) < 1e-10
            lower = lower(2:end, :);           % drop duplicated LE
        end
        xy = [flipud(xy(1:j, :)); lower];
    end

    % ---- Upper surface first = counter-clockwise = positive signed area
    nxt = circshift(xy, -1);
    if sum(xy(:, 1) .* nxt(:, 2) - nxt(:, 1) .* xy(:, 2)) < 0
        xy = flipud(xy);
    end

    % ---- t/c and camber are measured along y, so they need a level chord
    TE = (xy(1, :) + xy(end, :)) / 2;
    [~, iLE] = max(vecnorm(xy - TE, 2, 2));
    aoa = atan2d(xy(iLE, 2) - TE(2), TE(1) - xy(iLE, 1));
    if abs(aoa) > 2
        warning('%s: chord is inclined by %.1f deg; t/c and camber are not true section values.', ...
            baseName, aoa);
    end
end

function xy = normalizeAirfoil(xy)
% Shift LE to origin and scale chord to 1 (no derotation).
    [xLE, iLE] = min(xy(:, 1));
    yLE = xy(iLE, 2);
    chord = max(xy(:, 1)) - xLE;
    xy(:, 1) = (xy(:, 1) - xLE) / chord;
    xy(:, 2) = (xy(:, 2) - yLE) / chord;
end

function [xc, t, camber] = thicknessCamber(xy, n)
% Split at LE, interpolate both surfaces on a cosine-spaced grid,
% return thickness (yU - yL) and camber ((yU + yL)/2).
    [~, iLE] = min(xy(:, 1));
    up = xy(1:iLE, :);
    lo = xy(iLE:end, :);

    up = cleanSurface(up);
    lo = cleanSurface(lo);

    x0 = max(min(up(:, 1)), min(lo(:, 1)));
    x1 = min(max(up(:, 1)), max(lo(:, 1)));
    beta = linspace(0, pi, n)';
    xc = x0 + (x1 - x0) * 0.5 * (1 - cos(beta));   % clustered at LE and TE

    yU = interp1(up(:, 1), up(:, 2), xc, 'pchip');
    yL = interp1(lo(:, 1), lo(:, 2), xc, 'pchip');

    t = yU - yL;
    camber = 0.5 * (yU + yL);
end

function s = cleanSurface(s)
% Sort by x and remove duplicate x values (needed for interp1).
    [~, idx] = sort(s(:, 1));
    s = s(idx, :);
    [~, iu] = unique(s(:, 1), 'stable');
    s = s(iu, :);
end

function out = truncate(str, n)
    if numel(str) > n
        out = [str(1:n - 3) '...'];
    else
        out = str;
    end
end
