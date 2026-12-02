function [CapMat, ResMat, PowMat, TempMat, NodeNames] = getThermalMatricesFromFiles(motFileName)
    %GETTHERMALMATRICESFROMFILES Get the capacitance, resistance, and power
    %arrays for thermal model .cmf, .rmf, .pmf text files in the current
    %directory.

    % Copyright 2022-2026 The MathWorks, Inc.

    CapFileName = regexprep(motFileName, '\.mot$', '.cmf');
    ResFileName = regexprep(motFileName, '\.mot$', '.rmf');
    PowFileName = regexprep(motFileName, '\.mot$', '.pmf');
    TempFileName = regexprep(motFileName, '\.mot$', '.tmf');


    % Read 1-D files
    [CapVals, ~, CapMcadIdxes] = readMfFile1D(CapFileName);
    [PowVals, ~, ~] = readMfFile1D(PowFileName);
    [TempMat, NodeNames, ~] = readMfFile1D(TempFileName);

    % Detect the export layout. Legacy Motor-CAD exports omit the ambient
    % node (Motor-CAD index 0) from .cmf and .pmf but include it as the
    % first entry of .tmf and .rmf. Newer exports include it in all files.
    numNodes = length(TempMat);
    numCap = length(CapVals);
    hasAmbientInCap = any(CapMcadIdxes == 0);
    if numNodes == numCap + 1 && ~hasAmbientInCap
        % Legacy layout: add the ambient node as row 1
        CapMat = [0; CapVals];
        PowMat = [0; PowVals];
        ambientRow = 1;
    elseif numNodes == numCap && hasAmbientInCap
        % Ambient-included layout: use the files as they are
        CapMat = CapVals;
        PowMat = PowVals;
        ambientRow = find(CapMcadIdxes == 0);
    else
        error('getThermalMatricesFromFiles:UnrecognizedExportLayout', ...
              'Unrecognized Motor-CAD thermal matrix export layout: .tmf has %d nodes and .cmf has %d nodes.', ...
              numNodes, numCap);
    end

    % Fixed-temperature nodes, including ambient, are modeled with very
    % large capacitances
    isFixedTemp = TempMat ~= -10000000;
    isFixedTemp(ambientRow) = true;
    CapMat(isFixedTemp) = 1e20;

    % Read rmf file
    ResMat = readMfFile2D(ResFileName, numNodes);

end

function [array1d, nodeNames, mcadIdxes] = readMfFile1D(FileName)

    fid = fopen(FileName, 'rt');
    fgetl(fid); % first line not useful
    fgetl(fid); % second line contains number of nodes
    
    datacell = textscan(fid, '%d%s%f', 'Delimiter',';', 'CollectOutput', 1);

    mcadIdxes = double(datacell{1}); % Motor-CAD node indices
    nodeNames = datacell{2};     %a cell array of strings
    array1d = datacell{3};    %as a numeric array

    fclose(fid);
end

function array2d = readMfFile2D(FileName, numNodes)

    fileID = fopen(FileName,'r');

    % If error exit
    if fileID < 0
        disp('Error loading the file, exit')
        return
    end
    
    % Read first lines without useful info
    textscan(fileID, '%[^\n\r]', 3, 'WhiteSpace', '', 'ReturnOnError', false, 'EndOfLine', '\r\n');
    
    % Read resistance values
    formatSpec = '%s';    
    % Read the resistance values (one column per node, including ambient)
    for i=1:numNodes
        formatSpec = [formatSpec, '%f'];
    end
    formatSpec = [formatSpec, '%[^\n\r]'];
    dataArray = textscan(fileID, formatSpec, 'Delimiter', ';', 'TextType', 'string', 'ReturnOnError', false);
    fclose(fileID);
    
    % Generate the resistace matrix
    array2d = zeros(numNodes);
    
    % Create the matrix (R matrix in only 1 vector)
    dtmp = cell2mat(dataArray(1,2:numNodes+1));
    array2d(:) = dtmp(:);
end