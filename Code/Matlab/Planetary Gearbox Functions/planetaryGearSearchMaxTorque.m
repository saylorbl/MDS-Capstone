function planetaryGearSearchMaxTorque(tau_A, w_A, eta, minRPM)
% PLANETARYGEARSEARCHMAXTORQUE  Find the planetary gear tooth counts that give
% the HIGHEST output torque while still meeting the minimum output speed.
%
%   planetaryGearSearchMaxTorque(tau_A, w_A, eta, minRPM)
%
%   INPUTS
%     tau_A  : vector of input (sun) torques            [kg*cm]
%     w_A    : vector of input (sun) speeds             [RPM]
%              tau_A(i) and w_A(i) are evaluated together as one operating
%              point, so both vectors must be the same length.
%     eta    : efficiency factor (single value, 0 < eta <= 1), used for ALL
%              operating points.
%     minRPM : minimum required output speed |w_D|      [RPM]
%              (single value applied to ALL operating points)
%
%   There is no minTorque input here: torque is being maximized, so a torque
%   floor would not change which combo wins.
%
%   NOTATION (matches the hand-written notes)
%     A = sun gear teeth        B = planet gear teeth        D = ring gear teeth
%     w_A, tau_A = sun (input) speed / torque
%     w_D, tau_D = ring (output) speed / torque
%     Carrier is held fixed (w_C = 0), so the ring is the output.
%
%   GOVERNING EQUATIONS
%     eq.1 (Willis):  w_A*(A/(A+D)) = -w_D*(D/(D+A))     -> w_D = -w_A*A/D
%     eq.2 (COE)   :  w_A*tau_A*eta = -w_D*tau_D         -> tau_D = -w_A*tau_A*eta/w_D
%     Combining them: |tau_D| = eta*|tau_A|*D/A, so more torque simply means
%     a larger D/A ratio, which costs output speed (|w_D| = |w_A|*A/D).
%
%   DESIGN-SPACE REQUIREMENTS (rq1 - rq6 from the notes)
%     rq1) A <= B < D                (preference for easier carriage design)
%     rq2) D <= 50                   (max ring teeth)
%     rq3) A >= 10                   (min sun teeth)
%     rq4) A, B, D non-negative integers
%     rq5) (A + D)/3 is an integer   (3 planets must space evenly)
%     rq6) D = A + 2*B               (coaxial geometry)
%
%   ACCEPTANCE CRITERION
%     |w_D| >= minRPM
%
%   OPTIMUM (differs from planetaryGearSearch.m)
%     For each operating point, the best combo is the one with the largest
%     |tau_D| among those meeting minRPM. Then the single best result across
%     ALL operating points is reported. Exact ties are all kept.
%     Torque ties happen when two combos share the same D/A ratio.
%
%   UNITS NOTE
%     All torques are in kg*cm (kgf*cm). No unit conversion is needed, since
%     eq.2 only scales torque by the speed ratio and eta.
%
%   NOTE: This file has not been run in MATLAB by its author, so give it a
%   quick test with a sample input before relying on it.

%% ====================== USER SETTINGS (edit these) ======================
A_min       = 10;    % rq3: smallest allowed sun tooth count
D_max       = 50;    % rq2: largest allowed ring tooth count
nPlanets    = 3;     % rq5: number of planets (used in the spacing check)
tieTol      = 1e-9;  % relative tolerance for treating two torques as tied

% Graphic scaling. Pitch radius = teeth * cmPerTooth.
% 0.2 cm/tooth gives A = 10 -> 2 cm radius and D = 50 -> 10 cm radius,
% which matches the radius notes written next to rq2/rq3.
cmPerTooth  = 0.2;
ringWall    = 0.6;   % [cm] thickness drawn outside the ring pitch circle

%% ========================== INPUT CHECKS ================================
if nargin < 4
    error('Usage: planetaryGearSearchMaxTorque(tau_A, w_A, eta, minRPM)');
end
if numel(tau_A) ~= numel(w_A)
    error('tau_A and w_A must have the same number of elements.');
end
if ~isscalar(eta) || ~isscalar(minRPM)
    error('eta and minRPM must each be a single value.');
end
tau_A = tau_A(:);    % force column vectors so indexing is consistent
w_A   = w_A(:);
nPts  = numel(tau_A);

%% ================= STEP 1: BUILD LIST OF VALID (A,B,D) ==================
% Loop over A and B, get D from rq6, then check every requirement.
% Each row of 'combos' is [A  B  D].
combos = zeros(0,3);

for A = A_min:D_max                 % rq3 starts the A loop at A_min
    for B = A:D_max                 % rq1 says B >= A
        D = A + 2*B;                % rq6

        rq1 = (A <= B) && (B < D);
        rq2 = (D <= D_max);
        rq3 = (A >= A_min);
        rq4 = all([A B D] >= 0) && all(mod([A B D],1) == 0);
        rq5 = (mod(A + D, nPlanets) == 0);   % (A+D)/3 is an integer

        if rq1 && rq2 && rq3 && rq4 && rq5
            combos(end+1,:) = [A B D]; %#ok<AGROW>
        end
    end
end

nCombos = size(combos,1);
fprintf('\n%d tooth combinations satisfy rq1-rq6.\n', nCombos);
fprintf('Efficiency eta = %.3f | minRPM = %g\n', eta, minRPM);

A = combos(:,1);   B = combos(:,2);   D = combos(:,3);   %#ok<NASGU> column vectors

%% ============ STEP 2: EVALUATE EVERY OPERATING POINT ====================
% perIndexBest = rows of [index A B D w_D tau_D]: best combo(s) per index
perIndexBest = zeros(0,6);

fprintf('\n=================== ALL COMBINATIONS MEETING minRPM ===================\n');

for i = 1:nPts
    % ---- eq.1 (Willis, w_C = 0): output ring speed for every combo ----
    w_D   = -w_A(i) .* A ./ D;

    % ---- eq.2 (conservation of energy): output ring torque ------------
    tau_D = -(w_A(i) * tau_A(i) * eta) ./ w_D;

    % ---- acceptance criterion (speed only) ----------------------------
    isValid = (abs(w_D) >= minRPM);

    fprintf('\nIndex %d:  tau_A = %g kg*cm,  w_A = %g RPM\n', i, tau_A(i), w_A(i));

    if ~any(isValid)
        fprintf('   No combinations meet minRPM for this operating point.\n');
        continue
    end

    fprintf('   %4s %4s %4s | %12s %14s\n', 'A', 'B', 'D', 'w_D [RPM]', 'tau_D [kg*cm]');
    fprintf('   %s\n', repmat('-',1,47));
    for k = find(isValid)'
        fprintf('   %4d %4d %4d | %12.2f %14.2f\n', A(k), B(k), D(k), w_D(k), tau_D(k));
    end

    % ---- optimum: largest |tau_D| among the valid combos (ties kept) ---
    bestTau = max(abs(tau_D(isValid)));
    isBest  = isValid & (abs(abs(tau_D) - bestTau) <= tieTol*max(bestTau, 1));
    for k = find(isBest)'
        perIndexBest(end+1,:) = [i A(k) B(k) D(k) w_D(k) tau_D(k)]; %#ok<AGROW>
    end
end

%% ============ STEP 3: BEST COMBO PER OPERATING POINT ====================
fprintf('\n=================== BEST PER INDEX (max torque) ===================\n');
if isempty(perIndexBest)
    fprintf('No operating point had a combination meeting minRPM. Nothing to plot.\n\n');
    return
end

fprintf('%6s | %4s %4s %4s | %12s %14s\n', 'Index', 'A', 'B', 'D', 'w_D [RPM]', 'tau_D [kg*cm]');
fprintf('%s\n', repmat('-',1,57));
for r = 1:size(perIndexBest,1)
    fprintf('%6d | %4d %4d %4d | %12.2f %14.2f\n', perIndexBest(r,1), perIndexBest(r,2), ...
            perIndexBest(r,3), perIndexBest(r,4), perIndexBest(r,5), perIndexBest(r,6));
end

%% ============ STEP 4: OVERALL BEST ACROSS ALL INDICES ===================
% Highest |tau_D| over the whole input set (exact ties are all kept).
overallTau = max(abs(perIndexBest(:,6)));
isOverall  = abs(abs(perIndexBest(:,6)) - overallTau) <= tieTol*max(overallTau, 1);
overall    = perIndexBest(isOverall,:);

fprintf('\n=================== OVERALL HIGHEST TORQUE ===================\n');
fprintf('%6s | %4s %4s %4s | %12s %14s\n', 'Index', 'A', 'B', 'D', 'w_D [RPM]', 'tau_D [kg*cm]');
fprintf('%s\n', repmat('-',1,57));
for r = 1:size(overall,1)
    fprintf('%6d | %4d %4d %4d | %12.2f %14.2f\n', overall(r,1), overall(r,2), ...
            overall(r,3), overall(r,4), overall(r,5), overall(r,6));
end
fprintf('\n');

%% ================= STEP 5: GRAPHIC OF THE OVERALL BEST ==================
nPlots = size(overall,1);
nCols  = ceil(sqrt(nPlots));
nRows  = ceil(nPlots / nCols);

figure('Name','Highest-torque planetary gear set','Color','w');
for r = 1:nPlots
    ax = subplot(nRows, nCols, r);
    drawPlanetary(ax, overall(r,2), overall(r,3), overall(r,4), cmPerTooth, ringWall, nPlanets);
    title(ax, sprintf('Index %d:  A=%d, B=%d, D=%d\n|w_D|=%.1f RPM, |tau_D|=%.1f kg*cm', ...
          overall(r,1), overall(r,2), overall(r,3), overall(r,4), ...
          abs(overall(r,5)), abs(overall(r,6))), 'FontSize', 9);
end
end % ===== end of main function =====


%% ======================== LOCAL HELPER FUNCTIONS ========================

function drawPlanetary(ax, A, B, D, cmPerTooth, ringWall, nPlanets)
% Draw sun (A), planets (B) and ring (D) as pitch circles, to scale.
% Radii are in cm: radius = teeth * cmPerTooth.

rA = A * cmPerTooth;                 % sun radius
rB = B * cmPerTooth;                 % planet radius
rD = D * cmPerTooth;                 % ring pitch radius
carrierR = rA + rB;                  % distance from center to each planet center

hold(ax, 'on');

% ---- ring gear: pitch circle plus an outer wall circle -----------------
drawCircle(ax, 0, 0, rD,           [0.85 0.85 0.85], 0.0);
drawCircle(ax, 0, 0, rD + ringWall, 'none',          0.0);

% ---- sun gear ----------------------------------------------------------
drawCircle(ax, 0, 0, rA, [0.60 0.80 1.00], 0.8);
text(ax, 0, 0, sprintf('A\n%d', A), 'HorizontalAlignment','center', 'FontSize', 8);

% ---- planet gears (evenly spaced, first one at the top like the sketch) -
for p = 0:nPlanets-1
    ang = pi/2 + 2*pi*p/nPlanets;
    cx  = carrierR * cos(ang);
    cy  = carrierR * sin(ang);
    drawCircle(ax, cx, cy, rB, [1.00 0.85 0.60], 0.8);
    plot(ax, cx, cy, 'k.', 'MarkerSize', 6);   % planet pin
    text(ax, cx, cy - 0.35*rB, sprintf('B\n%d', B), ...
         'HorizontalAlignment','center', 'FontSize', 8);
end

text(ax, 0, -(rD + ringWall) - 0.6, sprintf('D = %d', D), ...
     'HorizontalAlignment','center', 'FontSize', 8);

axis(ax, 'equal');
axis(ax, 'off');
lim = rD + ringWall + 1.2;
xlim(ax, [-lim lim]);
ylim(ax, [-lim lim]);
hold(ax, 'off');
end


function drawCircle(ax, cx, cy, r, faceColor, faceAlpha)
% Draw a circle outline, optionally filled. Avoids toolbox-only functions.
t = linspace(0, 2*pi, 200);
x = cx + r*cos(t);
y = cy + r*sin(t);
if ischar(faceColor) || isstring(faceColor)      % 'none' -> outline only
    plot(ax, x, y, 'k', 'LineWidth', 1);
else
    fill(ax, x, y, faceColor, 'FaceAlpha', faceAlpha, 'EdgeColor', 'k', 'LineWidth', 1);
end
end
