classdef tVerifyShippedModelsAmbientMask < AmbientFixTestCase
    % TVERIFYSHIPPEDMODELSAMBIENTMASK Ambient-node fix, offline
    % verification step 2a. These tests do not need Motor-CAD.
    %
    % The fix changed powerLossDistributorImplementation from
    %   nodeloss(1) = 0                 (ambient assumed to be row 1)
    % to
    %   nodeloss(CapMat >= 1e20) = 0    (all fixed-temperature nodes)
    % For the models shipped in models/*_ROM.slx, this must not change
    % the results. These tests check that, using the data stored in each
    % model workspace:
    %   1. CapMat(1) is at least 1e20 (ambient is fixed and at row 1).
    %   2. The other fixed-temperature rows are coolant nodes (which are
    %      zeroed anyway) or receive no loss share in
    %      LossDistrForEachType.
    %   3. The new and the original (pre-fix) loss distributor give the
    %      same node losses for many operating points.
    %
    % Results go to tVerifyShippedModelsAmbientMask.log in this folder.
    % The log is overwritten each time this class runs.

    % Copyright 2026 The MathWorks, Inc.

    properties (TestParameter)
        modelName = {'e5_IM_HWJ_ROM', 'e8_IPMSM_HWJandVent_ROM', ...
            'e8_PMSM_SprayMultiNozzle_ROM', 'DriveCycle_e8_IPMSM_HWJandVent_ROM', ...
            'SimscapeSystemLevel_e8_IPMSM_HWJandVent_ROM'}
    end

    properties (Constant)
        FixedCap = 1e20
        NumOperatingPoints = 200
    end

    properties (SetAccess = private)
        ModelData struct % One field per model, read in class setup
    end

    methods (Static)
        function title = logTitle()
            title = "Ambient-node fix verification: shipped models (step 2a)";
        end
    end

    methods (TestClassSetup)
        function readModelWorkspaces(test)
            % Load each model once and copy the variables the tests need
            names = ["CapMat", "LossDistrForEachType", "CoolantArrayIdxs", ...
                "TrefStator", "StatorCopperTempCoefResistivity", ...
                "TrefRotor", "RotorCopperTempCoefResistivity"];
            data = struct();
            for m = string(test.modelName)
                modelPath = findModelInProject(m);
                test.TestLog.line("Model %s: %s", m, string(modelPath));
                test.assertNotEmpty(modelPath, "Model not found in the project: " + m);
                wasLoaded = bdIsLoaded(m);
                if wasLoaded
                    isDirty = strcmp(get_param(m, 'Dirty'), 'on');
                    test.TestLog.line("  already open (unsaved changes: %d)", isDirty);
                    test.assertFalse(isDirty, "Model " + m + " is open with unsaved changes. " + ...
                        "Save or close it so the test checks the shipped file.");
                end
                load_system(modelPath);
                wks = get_param(m, 'ModelWorkspace');
                s = struct();
                for n = names
                    if hasVariable(wks, n)
                        s.(n) = getVariable(wks, n);
                    else
                        s.(n) = [];
                    end
                end
                if ~wasLoaded
                    close_system(m, 0);
                end
                data.(m) = s;
            end
            test.ModelData = data;
        end
    end

    methods (Test)
        function testAmbientIsFixedAtRowOne(test, modelName)
            test.beginTest(modelName + ": CapMat(1) >= 1e20");
            d = test.ModelData.(modelName);
            test.assertNotEmpty(d.CapMat, 'CapMat is not in the model workspace.');
            CapMat = d.CapMat(:);
            fixedRows = find(CapMat >= test.FixedCap)';
            test.logLine("numel(CapMat)  : %d", numel(CapMat));
            test.logLine("CapMat(1)      : %g", CapMat(1));
            test.logLine("Fixed-T rows   : %s", mat2str(fixedRows));
            test.verifyGreaterThanOrEqual(CapMat(1), test.FixedCap, ...
                'Row 1 (ambient) must be a fixed-temperature node.');
        end

        function testOtherFixedRowsGetNoLoss(test, modelName)
            test.beginTest(modelName + ": fixed-T rows other than row 1 get no loss");
            d = test.ModelData.(modelName);
            CapMat = d.CapMat(:);
            LossDistr = d.LossDistrForEachType;
            test.assertEqual(size(LossDistr, 2), numel(CapMat), ...
                'LossDistrForEachType must have one column per node.');

            otherFixedRows = find(CapMat >= test.FixedCap)';
            otherFixedRows(otherFixedRows == 1) = [];
            coolantRows = d.CoolantArrayIdxs(:)';
            test.logLine("Coolant rows                 : %s", mat2str(coolantRows));
            notCoolant = strings(0,1);
            for r = otherFixedRows
                share = sum(abs(LossDistr(:, r)));
                isCoolant = ismember(r, coolantRows);
                test.logLine("Row %3d: coolant=%d, total loss share=%g", r, isCoolant, share);
                if ~isCoolant && share ~= 0
                    notCoolant(end+1) = string(r); %#ok<AGROW>
                end
            end
            test.verifyEmpty(notCoolant, ...
                "These fixed-temperature rows are not coolant nodes and get a loss share, " + ...
                "so the new mask changes their loss: " + strjoin(notCoolant, ", "));
        end

        function testNewAndLegacyDistributorAgree(test, modelName)
            test.beginTest(modelName + ": new and original loss distributor agree");
            d = test.ModelData.(modelName);
            CapMat = d.CapMat(:);
            numStates = numel(CapMat);
            numLossTypes = size(d.LossDistrForEachType, 1);

            oldRng = rng(20261201, 'twister');
            test.addTeardown(@rng, oldRng);

            maxAbsDiff = 0;
            maxLoss = 0;
            for k = 1:test.NumOperatingPoints
                Tnodes = 20 + 160*rand(numStates, 1);          % 20..180 degC
                lossEachType = 500*rand(numLossTypes, 1);     % 0..500 W
                if k == 1
                    lossEachType = 100*ones(numLossTypes, 1); % plain case
                end
                args = {Tnodes, lossEachType, d.TrefStator, d.StatorCopperTempCoefResistivity, ...
                    d.TrefRotor, d.RotorCopperTempCoefResistivity, d.LossDistrForEachType, ...
                    numStates, CapMat, d.CoolantArrayIdxs};
                newLoss = mcadROM.mfun.powerLossDistributorImplementation(args{:});
                oldLoss = legacyPowerLossDistributor(args{:});
                maxAbsDiff = max(maxAbsDiff, max(abs(newLoss - oldLoss)));
                maxLoss = max(maxLoss, max(abs(oldLoss)));
            end
            test.logLine("Operating points  : %d (random temperatures and losses, seed 20261201)", ...
                test.NumOperatingPoints);
            test.logLine("Loss types        : %d", numLossTypes);
            test.logLine("Max node loss     : %.6g W", maxLoss);
            test.logLine("Max |new - old|   : %.3g W", maxAbsDiff);
            test.verifyLessThanOrEqual(maxAbsDiff, 1e-12*max(1, maxLoss), ...
                'The fix changes the node losses for this shipped model.');
        end
    end
end

function nodeloss = legacyPowerLossDistributor(Tnodes, lossEachType, ...
    TrefStator, StatorCopperTempCoefResistivity, TrefRotor, RotorCopperTempCoefResistivity, ...
    LossDistrForEachType, numStates, CapMat, CoolantArrayIdxs)
    % Copy of mcadROM.mfun.powerLossDistributorImplementation as released
    % in version 21.2.2, before the ambient-node fix. Used only as the
    % reference for testNewAndLegacyDistributorAgree.

    idxStatorCopperLoss = 1;
    LossDistrForStatorCopperLoss = LossDistrForEachType(idxStatorCopperLoss,:);
    statorCopperLoss = lossEachType(idxStatorCopperLoss);
    statorCopperLossNodes = LossDistrForStatorCopperLoss'*statorCopperLoss;
    statorCopperNodes = LossDistrForStatorCopperLoss(:)>0;
    statorCopperNodes(CoolantArrayIdxs) = false;
    TstatorAvg = sum(Tnodes(statorCopperNodes).*CapMat(statorCopperNodes)/sum(CapMat(statorCopperNodes)));
    temperatureFactorStatorCopper = (1 + (TstatorAvg-20)*StatorCopperTempCoefResistivity)/(1 + (TrefStator-20)*StatorCopperTempCoefResistivity);

    idxRotorCopperLoss = 2;
    LossDistrForRotorCopperLoss = LossDistrForEachType(idxRotorCopperLoss,:);
    rotorCopperLoss = lossEachType(idxRotorCopperLoss);
    rotorCopperLossNodes = LossDistrForRotorCopperLoss'*rotorCopperLoss;
    rotorCopperNodes = LossDistrForRotorCopperLoss(:)>0;
    rotorCopperNodes(CoolantArrayIdxs) = false;
    TrotorAvg = sum(Tnodes(rotorCopperNodes).*CapMat(rotorCopperNodes)/sum(CapMat(rotorCopperNodes)));
    temperatureFactorRotorCopper = (1 + (TrotorAvg-20)*RotorCopperTempCoefResistivity)/(1 + (TrefRotor-20)*RotorCopperTempCoefResistivity);

    otherlossNodes = zeros(numStates,1);
    for idxLoss = 1:length(lossEachType)
        if idxLoss ~= idxStatorCopperLoss && idxLoss ~= idxRotorCopperLoss
            otherlossNodes = otherlossNodes + LossDistrForEachType(idxLoss,:)'*lossEachType(idxLoss);
        end
    end

    nodeloss = zeros(numStates,1);
    nodeloss(:) = statorCopperLossNodes.*temperatureFactorStatorCopper + rotorCopperLossNodes.*temperatureFactorRotorCopper + otherlossNodes;

    nodeloss(1) = 0; % Original behavior: ambient assumed to be row 1
    nodeloss(CoolantArrayIdxs) = 0;
end
