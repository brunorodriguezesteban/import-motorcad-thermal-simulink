classdef tPowerLossDistributorImplementation < matlab.unittest.TestCase
    % Unit tests for mcadROM.mfun.powerLossDistributorImplementation

    % Copyright 2026 The MathWorks, Inc.

    properties
        funcUnderTest = @mcadROM.mfun.powerLossDistributorImplementation
    end

    properties (TestParameter)
        ambientRow = {1, 3, 5}
    end

    methods (Test)

        function testFixedTemperatureNodesHaveNoLoss(test, ambientRow)
            % Loss on fixed-temperature nodes (CapMat = 1e20), such as
            % ambient, is zeroed wherever the node is in the vector.
            numStates = 5;
            CapMat = [100; 200; 300; 400; 500];
            CapMat(ambientRow) = 1e20;

            % Each loss type is spread evenly over all nodes, including
            % the fixed-temperature node.
            numLossTypes = 3;
            LossDistrForEachType = ones(numLossTypes, numStates)/numStates;
            lossEachType = [10; 20; 30];
            Tnodes = 20*ones(numStates, 1); % no copper temperature correction
            CoolantArrayIdxs = zeros(0,1);

            nodeloss = test.funcUnderTest(Tnodes, lossEachType, 20, 0.004, 20, 0.004, ...
                LossDistrForEachType, numStates, CapMat, CoolantArrayIdxs);

            test.verifyEqual(nodeloss(ambientRow), 0, ...
                'Loss on the fixed-temperature node must be zero.');
            otherRows = setdiff(1:numStates, ambientRow);
            test.verifyEqual(nodeloss(otherRows), sum(lossEachType)/numStates*ones(numStates-1,1), ...
                'AbsTol', 1e-12, 'Loss on free nodes must not change.');
        end

        function testCoolantNodesHaveNoLoss(test)
            % Loss on coolant nodes is zeroed.
            numStates = 4;
            CapMat = [1e20; 100; 200; 300];
            LossDistrForEachType = ones(2, numStates)/numStates;
            Tnodes = 20*ones(numStates, 1);
            CoolantArrayIdxs = 4;

            nodeloss = test.funcUnderTest(Tnodes, [8; 8], 20, 0.004, 20, 0.004, ...
                LossDistrForEachType, numStates, CapMat, CoolantArrayIdxs);

            test.verifyEqual(nodeloss([1 4]), [0; 0]);
            test.verifyEqual(nodeloss([2 3]), [4; 4], 'AbsTol', 1e-12);
        end

    end
end
