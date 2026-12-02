classdef tVerifyWithMotorCAD < AmbientFixTestCase
    % TVERIFYWITHMOTORCAD Ambient-node fix, verification step 3. These
    % tests NEED Motor-CAD and PyMotorCAD (ansys.motorcad.core).
    %
    % Normally run through runMotorCADVerification (project root), which
    % also bundles the results into a zip file. Run it once with a NEW
    % Motor-CAD version (ambient included in the exports) and once with a
    % PRE-2025 version (legacy exports). The layout is detected and
    % recorded automatically. tVerifyMotorCADResults then compares the
    % two runs offline.
    %
    % Optional: to make the test check that a specific layout was produced,
    % set MCAD_EXPECTED_LAYOUT to "ambientIncluded" or "legacy".
    %
    % Tests:
    %   testExportIsReadable          Opens each .mot file (the step that
    %       failed with Defect 1), detects the export layout, and checks
    %       the matrices read from the files: one ambient node, ambient
    %       fixed (CapMat = 1e20), consistent sizes, both readers agree,
    %       and the steady-state ambient temperature is correct. It saves
    %       a snapshot MotorCADExport_<model>_<layout>.mat in this folder.
    %   testThermalInterfaceSuitePasses  Runs the existing
    %       test/mcadinterface/tThermalInterface.m suite.
    %   testRegeneratedROMMatchesMotorCAD  Regenerates the e5, e8, and
    %       e8 multi-nozzle spray ROMs with the same settings as
    %       GenerateSimulinkThermalModel.mlx, and compares each one with
    %       Motor-CAD at the breakpoints used in
    %       ValidateSimulinkThermalModel.mlx. The ROMs are generated with
    %       temporary names (vfy_*) and are not saved, so the shipped
    %       models in models/ are not changed. A plot of each comparison
    %       is saved as a .png file in this folder.
    %
    % Motor-CAD executable: MCAD_EXE if set, otherwise the newest one that
    % findMotorCADExecutables finds. It is passed to PyMotorCAD with
    % set_motorcad_exe, so MOTORCAD_ACTIVEX is not needed.
    %
    % If Motor-CAD or PyMotorCAD is not available, all tests are skipped
    % (Incomplete) and the log says why.
    %
    % Results go to tVerifyWithMotorCAD.log in this folder. The log, the
    % .png files, and the snapshot for the layout tested are overwritten
    % each time this class runs.
    %
    % Generating the ROMs takes a long time (one Motor-CAD solve per
    % breakpoint, plus Lab loss maps at three DC bus voltages for e8).

    % Copyright 2026 The MathWorks, Inc.

    properties (TestParameter)
        motFile = struct( ...
            'e5_IM_HWJ',           "data/e5_IM_HWJ.mot", ...
            'e8_IPMSM_HWJandVent', "data/e8_IPMSM_HWJandVent.mot")
        romCase = {'e5_IM_HWJ', 'e8_IPMSM_HWJandVent', 'e8_PMSM_SprayMultiNozzle'}
    end

    properties (Constant)
        FixedCap = 1e20
        FreeNodeTemp = -10000000
        KnownLayouts = ["legacy", "ambientIncluded"]
    end

    properties (SetAccess = private)
        MotorCADExe (1,1) string = "" % Executable that PyMotorCAD starts
        TestFolder (1,1) string = ""
        ExpectedLayout (1,1) string = ""
        SkipReason (1,1) string = "" % Not empty when Motor-CAD is unavailable
    end

    methods (Static)
        function title = logTitle()
            title = "Ambient-node fix verification: with Motor-CAD (step 3)";
        end
    end

    methods (TestClassSetup)
        function checkMotorCADAvailable(test)
            test.TestFolder = string(fileparts(mfilename('fullpath')));
            log = test.TestLog;

            test.ExpectedLayout = string(getenv('MCAD_EXPECTED_LAYOUT'));
            if test.ExpectedLayout == ""
                log.line("MCAD_EXPECTED_LAYOUT is not set: the detected layout is logged but not checked.");
            else
                log.line("MCAD_EXPECTED_LAYOUT = %s", test.ExpectedLayout);
                test.assertTrue(ismember(test.ExpectedLayout, test.KnownLayouts), ...
                    "MCAD_EXPECTED_LAYOUT must be one of: " + strjoin(test.KnownLayouts, ", "));
            end

            % 1) PyMotorCAD must be importable
            mod = [];
            try
                pe = pyenv;
                log.line("Python     : %s (%s)", string(pe.Version), string(pe.Executable));
                mod = py.importlib.import_module('ansys.motorcad.core');
            catch ex
                test.SkipReason = "PyMotorCAD (ansys.motorcad.core) is not available: " + string(ex.message);
            end
            if ~isempty(mod)
                try
                    log.line("PyMotorCAD : %s", string(char(py.str(py.getattr(mod, '__version__')))));
                catch
                    log.line("PyMotorCAD : (version not reported)");
                end
                % 2) Choose the Motor-CAD executable
                test.selectMotorCADExecutable(mod);
            end
            if test.SkipReason == "" && ~isempty(mod)
                % 3) Motor-CAD itself must start (installed and licensed)
                try
                    mcad = mod.MotorCAD();
                    try
                        log.line("Motor-CAD  : %s", string(char(py.str(mcad.connection.program_version))));
                    catch
                        log.line("Motor-CAD  : (version not reported)");
                    end
                    mcad.quit();
                catch ex
                    test.SkipReason = "Motor-CAD could not be started: " + string(ex.message);
                end
            end
            if test.SkipReason ~= ""
                log.line("SKIPPED: %s", test.SkipReason);
            end
        end
    end

    methods (Access = private)
        function selectMotorCADExecutable(test, mod)
            % Tell PyMotorCAD which Motor-CAD to start. Uses MCAD_EXE if set
            % (runMotorCADVerification sets it for each installed version),
            % otherwise the newest Motor-CAD found on this computer.
            % Without this, PyMotorCAD finds Motor-CAD only through the
            % PYMOTORCAD_EXE or MOTORCAD_ACTIVEX environment variables.
            log = test.TestLog;
            exe = string(getenv('MCAD_EXE'));
            if exe ~= ""
                log.line("MCAD_EXE   : %s", exe);
                if ~isfile(exe)
                    test.SkipReason = "MCAD_EXE does not point to a file: " + exe;
                    return
                end
            else
                [exes, searched] = findMotorCADExecutables();
                log.line("MCAD_EXE is not set. Searched for Motor-CAD in:");
                for s = searched'
                    log.line("  %s", s);
                end
                log.line("Found %d Motor-CAD executable(s):", numel(exes));
                for e = exes'
                    log.line("  %s", e);
                end
                if isempty(exes)
                    test.SkipReason = "Motor-CAD was not found on this computer (see the places searched above). " + ...
                        "Install Motor-CAD, or give its executable: runMotorCADVerification(""C:\...\Motor-CAD.exe""), " + ...
                        "or set the MCAD_EXE environment variable before running this class.";
                    return
                end
                exe = exes(1);
            end
            owner = mod;
            if ~py.hasattr(owner, 'set_motorcad_exe')
                try
                    owner = py.importlib.import_module('ansys.motorcad.core.rpc_client_core');
                catch
                end
            end
            if ~py.hasattr(owner, 'set_motorcad_exe')
                test.SkipReason = "This PyMotorCAD version has no set_motorcad_exe. Upgrade it with: " + ...
                    "pip install --user --upgrade ansys-motorcad-core (runMotorCADVerification does it automatically).";
                return
            end
            try
                owner.set_motorcad_exe(char(exe));
            catch ex
                test.SkipReason = "PyMotorCAD did not accept the Motor-CAD executable " + exe + ": " + string(ex.message);
                return
            end
            test.MotorCADExe = exe;
            log.line("Motor-CAD executable used: %s", exe);
        end
    end

    methods (TestMethodSetup)
        function closeNewFiguresAfterTest(test)
            % Close figures that a test leaves open, also when it errors
            % (for example the plots of compareSimulinkAndMcadAtBkpt or of
            % the nested tThermalInterface run)
            figsBefore = findall(groot, 'Type', 'figure');
            test.addTeardown(@() close(newFigures(figsBefore)));
        end
    end

    methods (Test)
        function testExportIsReadable(test, motFile)
            [~, model] = fileparts(motFile);
            test.beginTest(model + ": Motor-CAD export is read correctly");
            test.skipIfMotorCADUnavailable();
            mot = char(test.projectFile(motFile));

            % Delete the export files of an earlier run (possibly with
            % another Motor-CAD version), so that only files written by this
            % Motor-CAD can be read
            exports = matrixExportFiles(mot);
            for f = exports(isfile(exports))'
                delete(f);
            end
            test.assertFalse(any(isfile(exports)), ...
                "Cannot delete the export files of an earlier run (are they open?): " + ...
                strjoin(exports(isfile(exports)), ", "));
            % Tolerance for a file server with another clock
            exportStart = datetime('now') - minutes(1);

            % The constructor runs a steady-state solve, exports the
            % matrices, and reads them. Defect 1 made this step error.
            t0 = tic;
            intf = ThermalInterfaceProbe(mot);
            test.addTeardown(@delete, intf);
            for f = exports'
                test.assertTrue(isfile(f), "Motor-CAD did not write the export file " + f);
                d = dir(f);
                test.assertGreaterThanOrEqual(datetime(d.datenum, 'ConvertFrom', 'datenum'), exportStart, ...
                    "The export file is older than this test: " + f);
            end
            test.logLine("Motor-CAD version : %s", intf.motorCADVersion());
            test.logLine("Interface created : %.1f s", toc(t0));

            % Layout of the files that this Motor-CAD version wrote
            info = classifyExportLayout(mot);
            test.logLine("Export layout     : %s", info.Layout);
            test.logLine("  .cmf entries %d (ambient %s), .pmf entries %d, .tmf entries %d (ambient %s)", ...
                info.NumCmf, yesNo(info.CmfHasAmbient), info.NumPmf, info.NumTmf, yesNo(info.TmfHasAmbient));
            test.verifyTrue(ismember(info.Layout, test.KnownLayouts), ...
                "The export layout is not recognized: " + info.Layout);
            if test.ExpectedLayout ~= ""
                test.verifyEqual(info.Layout, test.ExpectedLayout, ...
                    'The export layout is not the one expected for this Motor-CAD version (MCAD_EXPECTED_LAYOUT).');
            end
            % Plan assumption: .rmf has one data row per .tmf entry in both
            % layouts. (readMfFile2D reads only that many rows, so it would
            % not notice extra or missing rows by itself.)
            test.logLine("  .rmf data rows %d", info.NumRmfRows);
            test.verifyEqual(info.NumRmfRows, info.NumTmf, ...
                'The .rmf file must have one data row per .tmf entry.');

            % Remove the snapshot of a previous run for this layout, so a
            % failed run cannot leave an old snapshot behind
            snapFile = test.snapshotFile(model, info.Layout);
            if isfile(snapFile)
                delete(snapFile);
            end

            % Matrices as read by the fixed reader
            [CapMat, ResMat, PowMat, TempMat, McadIdxes] = ...
                mcadinterface.ThermalInterface.readThermalMatrixFiles(mot);
            numNodes = numel(McadIdxes);
            ambientRow = find(McadIdxes == 0);
            test.logLine("Nodes             : %d", numNodes);
            test.logLine("Ambient row       : %s", mat2str(ambientRow'));
            test.logLine("Fixed-T rows      : %s", mat2str(find(CapMat >= test.FixedCap)'));

            test.verifyNumElements(ambientRow, 1, 'There must be exactly one ambient node (Motor-CAD index 0).');
            test.verifyEqual(CapMat(ambientRow), test.FixedCap*ones(size(ambientRow)), ...
                'The ambient node must have CapMat = 1e20.');
            test.verifyEqual(size(ResMat), [numNodes numNodes], '.rmf size does not match the number of nodes.');
            test.verifyEqual([numel(CapMat) numel(PowMat) numel(TempMat)], numNodes*[1 1 1], ...
                'CapMat, PowMat, and TempMat must have one entry per node.');
            test.verifyEqual(numel(unique(McadIdxes)), numNodes, 'Motor-CAD indices must be unique.');
            isFixedInTmf = TempMat ~= test.FreeNodeTemp;
            test.verifyTrue(all(CapMat(isFixedInTmf) >= test.FixedCap), ...
                'Every node fixed in .tmf must have CapMat = 1e20.');
            if numel(intf.NodeNames) == numNodes && isscalar(ambientRow)
                test.logLine("Ambient node name : %s", string(intf.NodeNames{ambientRow}));
            end
            test.logLine("Ambient fixed in .tmf: %s (.tmf value %g)", ...
                yesNo(all(isFixedInTmf(ambientRow))), TempMat(ambientRow));
            % Plan assumption: ambient is a fixed-temperature entry in .tmf.
            % The reader also forces it fixed, so if this fails the fix
            % still works, but the assumption must be reported to Ansys.
            test.verifyTrue(all(isFixedInTmf(ambientRow)), ...
                'Plan assumption broken: the ambient node is not fixed-temperature in .tmf.');

            % The interface must hold the same matrices
            test.verifyEqual(intf.CapMat, CapMat, 'Interface CapMat differs from the files.');
            test.verifyEqual(intf.ResMat, ResMat, 'Interface ResMat differs from the files.');
            test.verifyEqual(intf.TempMat, TempMat, 'Interface TempMat differs from the files.');
            test.verifyNumElements(intf.NodeNames, numNodes, 'There must be one node name per node.');
            test.verifyEqual(size(intf.Amat), [numNodes numNodes], 'Amat has the wrong size.');
            test.verifyTrue(all(isfinite(intf.Amat(:))), 'Amat has non-finite entries.');

            % The independent reader in utils must agree
            [CapU, ResU, PowU, TempU] = getThermalMatricesFromFiles(mot);
            relTol = 2e-3; % same as tThermalInterface
            test.verifyEqual(CapU, CapMat, 'RelTol', relTol, 'utils reader: CapMat differs.');
            test.verifyEqual(ResU, ResMat, 'RelTol', relTol, 'utils reader: ResMat differs.');
            test.verifyEqual(PowU, PowMat, 'RelTol', relTol, 'utils reader: PowMat differs.');
            test.verifyEqual(TempU, TempMat, 'RelTol', relTol, 'utils reader: TempMat differs.');

            % Motor-CAD steady state: ambient stays at Tambient
            intf.calculateThermalSteadyState();
            Tamb = intf.getSteadyStateTemperatureForNodeMcadIdxs(0);
            test.logLine("Steady-state ambient: %.4f degC (Tambient_degC = %.4f)", Tamb, intf.Tambient_degC);
            test.verifyEqual(Tamb, intf.Tambient_degC, 'AbsTol', 1e-6);

            % Snapshot for the cross-version comparison
            if ismember(info.Layout, test.KnownLayouts)
                snap = struct('Model', model, 'Layout', info.Layout, ...
                    'MotorCADVersion', intf.motorCADVersion(), 'MotorCADExe', test.MotorCADExe, ...
                    'Created', string(datetime('now')), ...
                    'CapMat', CapMat, 'ResMat', ResMat, 'PowMat', PowMat, ...
                    'TempMat', TempMat, 'McadIdxes', McadIdxes, ...
                    'NodeNames', {intf.NodeNames});
                snapFile = test.snapshotFile(model, info.Layout);
                save(snapFile, '-struct', 'snap');
                test.logLine("Snapshot saved    : %s", snapFile);
            end
        end

        function testThermalInterfaceSuitePasses(test)
            test.beginTest("Suite tThermalInterface passes");
            test.skipIfMotorCADUnavailable();
            test.logLine("Note: tThermalInterface checks hard-coded node indices for e5_IM_HWJ.mot;");
            test.logLine("a failure there can also mean that a new Motor-CAD numbers nodes differently.");
            test.runNestedSuite("test/mcadinterface/tThermalInterface.m");
        end

        function testRegeneratedROMMatchesMotorCAD(test, romCase)
            test.beginTest(romCase + ": regenerated ROM matches Motor-CAD");
            test.skipIfMotorCADUnavailable();
            c = romCaseDefinition(romCase);
            mot = char(test.projectFile(c.MotFile));
            modelName = "vfy_" + romCase + "_ROM";

            % 1) Generate the ROM, as in GenerateSimulinkThermalModel.mlx
            intf = ThermalInterfaceProbe(mot);
            test.addTeardown(@delete, intf);
            test.logLine("Motor-CAD version : %s", intf.motorCADVersion());
            layoutInfo = classifyExportLayout(mot);
            test.logLine("Export layout     : %s", layoutInfo.Layout);
            applySetup(intf, c.Setup);
            intf.Tambient_degC = c.TambientDegC;
            intf.updateModel();

            bdclose(char(modelName));
            test.addTeardown(@() bdclose(char(modelName)));
            test.logLine("Cooling systems   : %s", strjoin(string(c.CoolingSystems), ", "));
            test.logLine("Breakpoints       : %s", jsonencode(c.Bkpts));
            t0 = tic;
            if isempty(c.GenerateDCBusVoltage)
                [AmatND, ~, ~, TnodesInit] = intf.generateSimulinkReducedOrderModel( ...
                    modelName, c.CoolingSystems, c.Bkpts);
            else
                test.logLine("DC bus voltages   : %s", mat2str(c.GenerateDCBusVoltage));
                [AmatND, ~, ~, TnodesInit] = intf.generateSimulinkReducedOrderModel( ...
                    modelName, c.CoolingSystems, c.Bkpts, 'DCBusVoltage', c.GenerateDCBusVoltage);
            end
            test.logLine("Generation time   : %.0f s", toc(t0));
            delete(intf); % The ROM does not need it; avoids two Motor-CAD instances
            test.logLine("ROM states        : %d", numel(TnodesInit));
            test.verifyTrue(all(isfinite(AmatND(:))), 'The ROM A matrices have non-finite entries.');

            % 2) Compare the ROM structure with the shipped model
            rom = readRomWorkspace(modelName);
            test.logLine("ROM fixed-T rows  : %s", mat2str(find(rom.CapMat >= test.FixedCap)'));
            test.compareWithShippedModel(rom, c.ShippedModel);

            % 3) Compare with Motor-CAD, as in ValidateSimulinkThermalModel.mlx
            for k = 1:numel(c.ValidationBkptIdx)
                combo = c.ValidationBkptIdx{k};
                vIntf = ThermalInterfaceProbe(mot);
                cleanup = onCleanup(@() delete(vIntf));
                applySetup(vIntf, c.Setup);
                if ~isempty(c.ValidateDCBusVoltage)
                    vIntf.DCBusVoltage = c.ValidateDCBusVoltage;
                end
                figsBefore = findall(groot, 'Type', 'figure');
                t0 = tic;
                maxErr = compareSimulinkAndMcadAtBkpt(char(modelName), vIntf, combo, c.TorqueNm);
                clear cleanup
                test.logLine("Breakpoint %s, torque %g N*m: max |T_ROM - T_MotorCAD| = %.3f degC " + ...
                    "(shipped model: %.3f, limit %.1f, %.0f s)", ...
                    mat2str(combo), c.TorqueNm, maxErr, c.ShippedMaxErrDegC(k), c.MaxErrDegC, toc(t0));
                test.saveAndCloseNewFigures(figsBefore, romCase + "_bkpt" + strjoin(string(combo), ""));
                test.verifyLessThan(maxErr, c.MaxErrDegC, ...
                    "ROM error too large at breakpoint " + mat2str(combo));
            end
        end
    end

    methods (Access = private)
        function skipIfMotorCADUnavailable(test)
            % Called right after beginTest, so every skipped test is listed
            % in the log by name, as INCOMPLETE, with the reason
            if test.SkipReason ~= ""
                test.logLine("SKIPPED: %s", test.SkipReason);
            end
            test.assumeTrue(test.SkipReason == "", "Motor-CAD not available.");
        end

        function f = snapshotFile(test, model, layout)
            f = fullfile(test.TestFolder, "MotorCADExport_" + model + "_" + layout + ".mat");
        end

        function compareWithShippedModel(test, rom, shippedName)
            % The regenerated ROM must have the same nodes, fixed rows,
            % coolant rows, and loss types as the shipped model. Values are
            % only logged, because a different Motor-CAD version can
            % compute different values.
            shippedPath = findModelInProject(shippedName);
            test.assertNotEmpty(shippedPath, "Shipped model not found: " + shippedName);
            wasLoaded = bdIsLoaded(shippedName);
            if wasLoaded
                test.assertFalse(strcmp(get_param(shippedName, 'Dirty'), 'on'), ...
                    "Shipped model " + shippedName + " is open with unsaved changes.");
            end
            load_system(shippedPath);
            if ~wasLoaded
                test.addTeardown(@() close_system(shippedName, 0));
            end
            ref = readRomWorkspace(shippedName);

            test.logLine("Shipped model     : %s (%d states)", shippedName, numel(ref.CapMat));
            msg = " differs from the shipped model " + shippedName + ...
                " (this can also mean that this Motor-CAD version numbers nodes differently).";
            test.verifyEqual(numel(rom.CapMat), numel(ref.CapMat), "Number of nodes" + msg);
            if numel(rom.CapMat) ~= numel(ref.CapMat)
                return
            end
            test.verifyEqual(find(rom.CapMat >= test.FixedCap), find(ref.CapMat >= test.FixedCap), ...
                "Fixed-temperature rows" + msg);
            test.verifyEqual(sort(rom.CoolantArrayIdxs(:)), sort(ref.CoolantArrayIdxs(:)), ...
                "Coolant rows" + msg);
            test.verifyEqual(size(rom.LossDistrForEachType), size(ref.LossDistrForEachType), ...
                "LossDistrForEachType size" + msg);

            isFree = rom.CapMat < test.FixedCap & ref.CapMat < test.FixedCap;
            capRel = abs(rom.CapMat(isFree) - ref.CapMat(isFree)) ./ max(abs(ref.CapMat(isFree)), eps);
            test.logLine("Info: max relative CapMat difference vs shipped (free nodes): %.3g", maxOrZero(capRel));
            if isequal(size(rom.LossDistrForEachType), size(ref.LossDistrForEachType))
                test.logLine("Info: max |LossDistrForEachType difference| vs shipped     : %.3g", ...
                    max(abs(rom.LossDistrForEachType(:) - ref.LossDistrForEachType(:))));
            end
        end

        function saveAndCloseNewFigures(test, figsBefore, baseName)
            newFigs = newFigures(figsBefore);
            for i = 1:numel(newFigs)
                pngFile = fullfile(test.TestFolder, baseName + ".png");
                if i > 1
                    pngFile = fullfile(test.TestFolder, baseName + "_" + i + ".png");
                end
                try
                    exportgraphics(newFigs(i), pngFile);
                    test.logLine("Plot saved: %s", pngFile);
                catch ex
                    test.logLine("Could not save plot: %s", ex.message);
                end
                close(newFigs(i));
            end
        end
    end
end

% Local functions -----------------------------------------------------------

function c = romCaseDefinition(name)
    % Settings copied from GenerateSimulinkThermalModel.mlx (generation)
    % and ValidateSimulinkThermalModel.mlx (validation).
    % ShippedMaxErrDegC: max temperature error saved in the outputs of
    % ValidateSimulinkThermalModel.mlx for the shipped models.
    % MaxErrDegC: the limit, about 1 degC above the shipped error.
    switch name
        case 'e5_IM_HWJ'
            c.MotFile = "data/e5_IM_HWJ.mot";
            c.Setup = "none";
            c.TambientDegC = 20;
            c.CoolingSystems = {'Housing Water Jacket'};
            c.Bkpts = struct('w', [200, 2000, 4000, 7000], 'fr1', [3, 6, 10], 'Tin1', [20, 60]);
            c.GenerateDCBusVoltage = [];
            c.TorqueNm = 30;
            c.ValidationBkptIdx = {[1,1,1], [4,3,2]};
            c.ValidateDCBusVoltage = [];
            c.ShippedModel = "e5_IM_HWJ_ROM";
            c.ShippedMaxErrDegC = [0.955, 0.883];
            c.MaxErrDegC = 2;
        case 'e8_IPMSM_HWJandVent'
            c.MotFile = "data/e8_IPMSM_HWJandVent.mot";
            c.Setup = "none";
            c.TambientDegC = 25;
            c.CoolingSystems = {'Housing Water Jacket', 'Ventilated'};
            c.Bkpts = struct('w', [1000, 7000], 'fr1', [3, 10], 'fr2', [3, 10], ...
                'Tin1', [20, 40], 'Tin2', [20, 40]);
            c.GenerateDCBusVoltage = [200, 300, 400];
            c.TorqueNm = 70;
            c.ValidationBkptIdx = {[1,1,1,1,1], [2,2,2,2,2]};
            c.ValidateDCBusVoltage = 400;
            c.ShippedModel = "e8_IPMSM_HWJandVent_ROM";
            c.ShippedMaxErrDegC = [1.665, 1.867];
            c.MaxErrDegC = 3;
        case 'e8_PMSM_SprayMultiNozzle'
            c.MotFile = "data/e8_IPMSM_HWJandVent.mot";
            c.Setup = "multiNozzleSpray";
            c.TambientDegC = 25;
            c.CoolingSystems = {'Spray_RadialHousing', 'Housing Water Jacket', 'Spray_RadialRotor'};
            c.Bkpts = struct('w', [1000, 7000], 'fr1', [10, 20], 'Tin1', [20, 40], ...
                'fr2', [10, 15], 'Tin2', [15, 50], 'fr3', [10, 20], 'Tin3', [15, 45]);
            c.GenerateDCBusVoltage = [];
            c.TorqueNm = 70;
            c.ValidationBkptIdx = {ones(1,7), 2*ones(1,7)};
            c.ValidateDCBusVoltage = [];
            c.ShippedModel = "e8_PMSM_SprayMultiNozzle_ROM";
            c.ShippedMaxErrDegC = [5, 5];
            c.MaxErrDegC = 6;
        otherwise
            error('tVerifyWithMotorCAD:UnknownCase', 'Unknown ROM case: %s', name);
    end
end

function applySetup(intf, setupName)
    % Cooling-system settings applied before generation and validation
    switch setupName
        case "none"
        case "multiNozzleSpray"
            intf.Ventilated_Enable = false;
            intf.HousingWaterJacket_Enable = true;
            intf.SprayCooling_Enable = true;
            intf.SprayCoolingNozzleDefinition = int32(1); % grouped by source (multi-nozzle)
            intf.Spray_RadialHousing_Enable = true;
            intf.Spray_RadialRotor_Enable = true;
            intf.Spray_RadialHousing_FlowProportion_F = 0.6;
            intf.Spray_RadialRotor_FlowProportion_F = 0.6;
        otherwise
            error('tVerifyWithMotorCAD:UnknownSetup', 'Unknown setup: %s', setupName);
    end
end

function info = classifyExportLayout(motFullFile)
    % Detect the export layout from the raw files, independently of the
    % readers under test
    [~, cmfIdx] = readIndexes1D(strrep(motFullFile, '.mot', '.cmf'));
    [~, pmfIdx] = readIndexes1D(strrep(motFullFile, '.mot', '.pmf'));
    [~, tmfIdx] = readIndexes1D(strrep(motFullFile, '.mot', '.tmf'));
    info.NumCmf = numel(cmfIdx);
    info.NumPmf = numel(pmfIdx);
    info.NumTmf = numel(tmfIdx);
    info.NumRmfRows = countRmfRows(strrep(motFullFile, '.mot', '.rmf'));
    info.CmfHasAmbient = any(cmfIdx == 0);
    info.TmfHasAmbient = any(tmfIdx == 0);
    if info.NumTmf == info.NumCmf + 1 && ~info.CmfHasAmbient && info.TmfHasAmbient
        info.Layout = "legacy";
    elseif info.NumTmf == info.NumCmf && info.CmfHasAmbient && info.TmfHasAmbient
        info.Layout = "ambientIncluded";
    else
        info.Layout = "unrecognized";
    end
end

function [vals, idxes] = readIndexes1D(fileName)
    % Minimal parser for .cmf/.pmf/.tmf: 3 header lines, then one
    % "<index> <name> ... <value>" entry per line
    text = splitlines(string(fileread(fileName)));
    text = strtrim(text(4:end));
    text = cellstr(text(text ~= ""));
    tokens = regexp(text, '^(\d+).*?([-]?\d+\.?\d*(?:[Ee][-+]?\d+)?)\s*;?$', 'tokens', 'once');
    tokens = tokens(~cellfun(@isempty, tokens));
    idxes = cellfun(@(t) str2double(t{1}), tokens);
    vals = cellfun(@(t) str2double(t{2}), tokens);
end

function n = countRmfRows(fileName)
    % Number of data rows in .rmf: 4 header lines (as in readMfFile2D),
    % then one non-empty line per node
    text = splitlines(string(fileread(fileName)));
    text = strtrim(text(5:end));
    n = nnz(text ~= "");
end

function rom = readRomWorkspace(modelName)
    % ROM data used for the comparison with the shipped model
    wks = get_param(char(modelName), 'ModelWorkspace');
    for n = ["CapMat", "CoolantArrayIdxs", "LossDistrForEachType"]
        rom.(n) = getVariable(wks, char(n));
    end
    rom.CapMat = rom.CapMat(:);
end

function figs = newFigures(figsBefore)
    % Figures opened since figsBefore was taken
    figs = findall(groot, 'Type', 'figure');
    if isempty(figs) || isempty(figsBefore)
        return
    end
    figs = figs(~arrayfun(@(f) any(f == figsBefore), figs));
end

function s = yesNo(tf)
    if tf
        s = "yes";
    else
        s = "no";
    end
end

function m = maxOrZero(x)
    if isempty(x)
        m = 0;
    else
        m = max(x);
    end
end

function files = matrixExportFiles(motFullFile)
    % Files that Motor-CAD export_matrices writes next to the .mot file
    [folder, name] = fileparts(string(motFullFile));
    files = fullfile(folder, name + [".cmf"; ".rmf"; ".pmf"; ".tmf"; ".nmf"]);
end
