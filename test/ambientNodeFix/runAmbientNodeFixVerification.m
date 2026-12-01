function results = runAmbientNodeFixVerification(mode)
    % RUNAMBIENTNODEFIXVERIFICATION Run the verification of the ambient-node
    % fix (Defect 1: Motor-CAD exports now include the ambient node).
    %
    %   results = runAmbientNodeFixVerification()            % same as "offline"
    %   results = runAmbientNodeFixVerification("offline")   % no Motor-CAD needed
    %   results = runAmbientNodeFixVerification("motorcad")  % needs Motor-CAD
    %   results = runAmbientNodeFixVerification("colleague") % used by runMotorCADVerification
    %   results = runAmbientNodeFixVerification("all")
    %
    % Classes run by each mode:
    %                                     offline  motorcad  colleague  all
    %   tVerifyOfflineSuites                 x                  x        x
    %   tVerifyShippedModelsAmbientMask      x                  x        x
    %   tVerifyMotorCADResults               x                           x
    %   tVerifyWithMotorCAD                           x         x        x
    %
    %   tVerifyOfflineSuites             step 1 and 2b: tReadThermalMatrixFiles,
    %                                    test/libraries/mcadROM_lib/t*.m, and
    %                                    tExampleModels must all pass
    %   tVerifyShippedModelsAmbientMask  step 2a: CapMat(1) = 1e20 in the
    %                                    shipped models, and the new loss mask
    %                                    gives the same results as before
    %   tVerifyWithMotorCAD              step 3, needs Motor-CAD: read the
    %                                    exports, run tThermalInterface,
    %                                    regenerate and validate the ROMs.
    %                                    Normally run on a licensed computer
    %                                    through runMotorCADVerification.
    %   tVerifyMotorCADResults           step 3, offline: checks the result
    %                                    .zip files that runMotorCADVerification
    %                                    produced (put them in
    %                                    test/ambientNodeFix/motorcadResults)
    %                                    and compares the legacy and the
    %                                    ambient-included runs.
    %
    % Each test class writes <TestClass>.log in this folder. This function
    % also writes runAmbientNodeFixVerification.log with the summary. All
    % logs are overwritten at each run.

    % Copyright 2026 The MathWorks, Inc.

    arguments
        mode (1,1) string {mustBeMember(mode, ["offline", "motorcad", "colleague", "all"])} = "offline"
    end

    import matlab.unittest.TestRunner
    import matlab.unittest.TestSuite

    thisFolder = string(fileparts(mfilename('fullpath')));
    if isempty(matlab.project.rootProject)
        openProject(fullfile(thisFolder, "..", ".."));
    end

    classes = strings(0,1);
    if ismember(mode, ["offline", "colleague", "all"])
        classes = [classes; "tVerifyOfflineSuites"; "tVerifyShippedModelsAmbientMask"];
    end
    if ismember(mode, ["motorcad", "colleague", "all"])
        classes = [classes; "tVerifyWithMotorCAD"];
    end
    if ismember(mode, ["offline", "all"])
        classes = [classes; "tVerifyMotorCADResults"];
    end

    suites = cell(1, numel(classes));
    for k = 1:numel(classes)
        suites{k} = TestSuite.fromFile(fullfile(thisFolder, classes(k) + ".m"));
    end
    suite = [suites{:}];

    % Summary log (overwritten at each run). Mark it as running first, so
    % that an aborted run does not leave the summary of an older run.
    summaryFile = fullfile(thisFolder, "runAmbientNodeFixVerification.log");
    fid = fopen(summaryFile, 'w');
    if fid >= 0
        fprintf(fid, 'Ambient-node fix verification summary\r\nMode     : %s\r\n', mode);
        fprintf(fid, 'Started  : %s\r\nResult   : RUNNING (or aborted)\r\n', ...
            string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
        fclose(fid);
    end

    runner = TestRunner.withTextOutput;
    results = runner.run(suite);

    fid = fopen(summaryFile, 'w');
    if fid < 0
        warning('Cannot write the summary log: %s', summaryFile);
        return
    end
    closer = onCleanup(@() fclose(fid));
    fprintf(fid, 'Ambient-node fix verification summary\r\n');
    fprintf(fid, 'Mode     : %s\r\n', mode);
    fprintf(fid, 'Finished : %s\r\n', string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
    fprintf(fid, 'MATLAB   : %s\r\n\r\n', version);
    for c = classes'
        r = results(startsWith(string({results.Name}), c + "/"));
        fprintf(fid, '%-34s %3d passed, %3d failed, %3d incomplete   (details: %s.log)\r\n', ...
            c, nnz([r.Passed]), nnz([r.Failed]), nnz([r.Incomplete]), c);
    end
    fprintf(fid, '\r\n');
    for r = results(~[results.Passed])
        if r.Failed
            status = 'FAIL';
        else
            status = 'INCOMPLETE';
        end
        fprintf(fid, '[%s] %s\r\n', status, r.Name);
    end
    if all([results.Passed])
        fprintf(fid, 'Result   : PASSED\r\n');
    elseif any([results.Failed])
        fprintf(fid, 'Result   : FAILED\r\n');
    else
        fprintf(fid, 'Result   : INCOMPLETE\r\n');
    end
    fprintf('Summary written to %s\n', summaryFile);
end
