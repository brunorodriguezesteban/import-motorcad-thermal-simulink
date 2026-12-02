function zipFile = packageForMotorCADColleague(outputFolder)
    % PACKAGEFORMOTORCADCOLLEAGUE Create the .zip file to send to a
    % colleague who has a Motor-CAD license.
    %
    %   zipFile = packageForMotorCADColleague()            % zip on the Desktop
    %   zipFile = packageForMotorCADColleague(outputFolder)
    %
    % The zip file contains the project (registered project files only, so
    % no logs, results, or build artifacts). The colleague unzips it and
    % runs runMotorCADVerification, as described in
    % README_MotorCAD_Verification.txt. The function also prints a message
    % that you can paste into an email.
    %
    % When the colleague sends back result .zip files, put them unchanged in
    %   test/ambientNodeFix/motorcadResults
    % and run
    %   runAmbientNodeFixVerification
    % tVerifyMotorCADResults.log then shows the Motor-CAD results.

    % Copyright 2026 The MathWorks, Inc.

    arguments
        outputFolder (1,1) string = fullfile(string(getenv('USERPROFILE')), "Desktop")
    end

    prj = matlab.project.rootProject;
    if isempty(prj)
        prj = openProject(fullfile(fileparts(mfilename('fullpath')), "..", ".."));
    end
    root = string(prj.RootFolder);

    % The files the colleague needs must be in the project
    required = ["runMotorCADVerification.m", "README_MotorCAD_Verification.txt", ...
        "test/ambientNodeFix/AmbientFixLog.m", "test/ambientNodeFix/AmbientFixTestCase.m", ...
        "test/ambientNodeFix/ThermalInterfaceProbe.m", "test/ambientNodeFix/runAmbientNodeFixVerification.m", ...
        "test/ambientNodeFix/tVerifyOfflineSuites.m", "test/ambientNodeFix/tVerifyShippedModelsAmbientMask.m", ...
        "test/ambientNodeFix/tVerifyWithMotorCAD.m", "test/ambientNodeFix/findMotorCADExecutables.m"];
    for f = required
        full = fullfile(root, f);
        assert(isfile(full), 'packageForMotorCADColleague:MissingFile', 'Missing file: %s', full);
        if isempty(findFile(prj, full))
            addFile(prj, full);
        end
    end

    if ~isfolder(outputFolder)
        mkdir(outputFolder);
    end
    zipFile = fullfile(outputFolder, "ImportMotorCADThermalModel_MotorCADVerification_" + ...
        string(datetime('now'), 'yyyyMMdd') + ".zip");
    export(prj, char(zipFile));

    fprintf('\nCreated: %s\n', zipFile);
    fprintf('\n---- Message for your colleague ----------------------------------------\n');
    fprintf(['Hi,\n\nCould you run a short verification for me on a computer with Motor-CAD?\n\n' ...
        '1. Unzip the attached file.\n' ...
        '2. Start MATLAB and go to the unzipped folder.\n' ...
        '3. Type:  runMotorCADVerification\n' ...
        '4. When it says "Finished", send me the .zip files it shows (whatever the result).\n\n' ...
        'It needs no settings. It finds the Motor-CAD versions installed and tests them, newest\n' ...
        'first; each version takes from 30 minutes to a few hours. Details are in\n' ...
        'README_MotorCAD_Verification.txt.\n\nThanks!\n']);
    fprintf('------------------------------------------------------------------------\n\n');
end
