function [zipFile, info] = bundleMotorCADResults(results, started, outFolder)
    % BUNDLEMOTORCADRESULTS Pack the logs, plots, and export snapshots in
    % test/ambientNodeFix, plus a runInfo.json summary, into one .zip file.
    % Used by runMotorCADVerification. tVerifyMotorCADResults reads the
    % .zip files.
    %
    %   [zipFile, info] = bundleMotorCADResults(results, started, outFolder)
    %
    % results   - matlab.unittest.TestResult array of the run
    % started   - datetime when the run started
    % outFolder - folder for the .zip file

    % Copyright 2026 The MathWorks, Inc.

    arguments
        results matlab.unittest.TestResult
        started (1,1) datetime
        outFolder (1,1) string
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
    snaps = dir(fullfile(testFolder, "MotorCADExport_*.mat"));
    for k = 1:numel(snaps)
        s = load(fullfile(snaps(k).folder, snaps(k).name), 'Layout', 'MotorCADVersion');
        info.Layouts(end+1,1) = string(s.Layout);
        info.MotorCADVersion = string(s.MotorCADVersion);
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

    if ~isfolder(outFolder)
        mkdir(outFolder);
    end
    if isempty(info.Layouts)
        layoutTag = "noLayout";
    else
        layoutTag = strjoin(info.Layouts, "+");
    end
    host = info.Host;
    if host == ""
        host = "unknownHost";
    end
    baseName = "MotorCADVerification_" + layoutTag + "_" + ...
        matlab.lang.makeValidName(host) + "_" + string(datetime('now'), 'yyyyMMdd_HHmmss');

    infoName = "runInfo.json";
    fid = fopen(fullfile(testFolder, infoName), 'w');
    assert(fid >= 0, 'bundleMotorCADResults:CannotWrite', 'Cannot write %s', fullfile(testFolder, infoName));
    fprintf(fid, '%s', jsonencode(info, 'PrettyPrint', true));
    fclose(fid);
    cleanup = onCleanup(@() delete(fullfile(testFolder, infoName)));

    files = [dir(fullfile(testFolder, "*.log")); dir(fullfile(testFolder, "*.png")); ...
             dir(fullfile(testFolder, "MotorCADExport_*.mat")); dir(fullfile(testFolder, infoName))];
    zipFile = fullfile(outFolder, baseName + ".zip");
    zip(char(zipFile), {files.name}, char(testFolder));
end
