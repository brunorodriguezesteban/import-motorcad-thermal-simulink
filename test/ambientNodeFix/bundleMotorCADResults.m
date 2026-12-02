function [zipFile, info] = bundleMotorCADResults(results, started, outFolder, motorcadExe)
    % BUNDLEMOTORCADRESULTS Pack the logs, plots, and export snapshots in
    % test/ambientNodeFix, plus a runInfo.json summary, into one .zip file.
    % Used by runMotorCADVerification. tVerifyMotorCADResults reads the
    % .zip files.
    %
    %   [zipFile, info] = bundleMotorCADResults(results, started, outFolder)
    %   [zipFile, info] = bundleMotorCADResults(results, started, outFolder, motorcadExe)
    %
    % results     - matlab.unittest.TestResult array of the run
    % started     - datetime when the run started
    % outFolder   - folder for the .zip file
    % motorcadExe - Motor-CAD executable that the run used (recorded in
    %               runInfo.json; optional)

    % Copyright 2026 The MathWorks, Inc.

    arguments
        results matlab.unittest.TestResult
        started (1,1) datetime
        outFolder (1,1) string
        motorcadExe (1,1) string = ""
    end

    testFolder = string(fileparts(mfilename('fullpath')));

    info = struct();
    info.Started = string(started, 'yyyy-MM-dd HH:mm:ss');
    info.Finished = string(datetime('now'), 'yyyy-MM-dd HH:mm:ss');
    info.Host = string(getenv('COMPUTERNAME'));
    info.User = string(getenv('USERNAME'));
    info.MATLAB = string(version);
    info.Layouts = strings(0,1);
    info.MotorCADVersion = "unknown";
    info.MotorCADExe = motorcadExe;
    snaps = dir(fullfile(testFolder, "MotorCADExport_*.mat"));
    for k = 1:numel(snaps)
        try
            s = load(fullfile(snaps(k).folder, snaps(k).name), 'Layout', 'MotorCADVersion');
            info.Layouts(end+1,1) = string(s.Layout);
            info.MotorCADVersion = string(s.MotorCADVersion);
        catch ex
            warning('bundleMotorCADResults:BadSnapshot', 'Cannot read %s: %s', snaps(k).name, ex.message);
        end
    end
    info.Layouts = unique(info.Layouts);
    info.NumTests = numel(results);
    info.NumPassed = nnz([results.Passed]);
    info.NumFailed = nnz([results.Failed]);
    info.NumIncomplete = nnz([results.Incomplete]);
    info.NotPassed = string({results(~[results.Passed]).Name});
    isMcad = startsWith(string({results.Name}), "tVerifyWithMotorCAD/");
    info.NumMotorCADTests = nnz(isMcad);
    info.NumMotorCADPassed = nnz([results(isMcad).Passed]);
    info.NumOfflineTests = nnz(~isMcad);
    info.NumOfflinePassed = nnz([results(~isMcad).Passed]);

    if ~isfolder(outFolder)
        mkdir(outFolder);
    end
    % Short file name (long project paths are common), unique per
    % Motor-CAD version and run. The host and the full details are in
    % runInfo.json.
    if isempty(info.Layouts)
        layoutTag = "noLayout";
    else
        layoutTag = strjoin(replace(info.Layouts, "ambientIncluded", "new"), "+");
    end
    baseName = "MCADVerif_" + layoutTag + versionTag(motorcadExe) + "_" + ...
        string(datetime('now'), 'yyyyMMdd_HHmmss');

    infoName = "runInfo.json";
    fid = fopen(fullfile(testFolder, infoName), 'w');
    assert(fid >= 0, 'bundleMotorCADResults:CannotWrite', 'Cannot write %s', fullfile(testFolder, infoName));
    fprintf(fid, '%s', jsonencode(info, 'PrettyPrint', true));
    fclose(fid);
    cleanup = onCleanup(@() delete(fullfile(testFolder, infoName)));

    files = [dir(fullfile(testFolder, "*.log")); dir(fullfile(testFolder, "*.png")); ...
             dir(fullfile(testFolder, "MotorCADExport_*.mat")); dir(fullfile(testFolder, infoName))];
    zipFile = fullfile(outFolder, baseName + ".zip");
    n = 1;
    while isfile(zipFile)
        n = n + 1;
        zipFile = fullfile(outFolder, baseName + "_" + n + ".zip");
    end
    zip(char(zipFile), {files.name}, char(testFolder));
end

function tag = versionTag(exe)
    % "_2025_1_2" from ...\2025_1_2\Motor-CAD_2025_1_2.exe, "_v251" from
    % ...\ANSYS Inc\v251\..., otherwise ""
    tag = "";
    tok = string(regexp(exe, '20\d\d[_.R]\d+(?:[_.]\d+)?', 'match'));
    if isempty(tok)
        tok = string(regexp(exe, '(?<=[\\/])v\d{3}(?=[\\/])', 'match'));
    end
    if ~isempty(tok)
        tag = "_" + replace(tok(end), ".", "_");
    end
end
