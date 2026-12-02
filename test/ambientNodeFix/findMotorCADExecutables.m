function [exes, searched] = findMotorCADExecutables()
    % FINDMOTORCADEXECUTABLES Find the Motor-CAD executables installed on
    % this computer, newest version first.
    %
    %   [exes, searched] = findMotorCADExecutables()
    %
    % exes     - string column of full paths to Motor-CAD executables,
    %            newest version first (duplicates removed)
    % searched - string column describing every place that was searched,
    %            for the logs
    %
    % PyMotorCAD finds Motor-CAD only through the PYMOTORCAD_EXE,
    % MOTORCAD_ACTIVEX, or (newer versions) MOTORCAD_AUTOMATION
    % environment variable. MOTORCAD_ACTIVEX is set only
    % after "Defaults > Automation > Update to Current Version" in
    % Motor-CAD, and MATLAB does not see it if MATLAB was started before it
    % was set. This function also looks in:
    %   - the persistent user and system environment (registry)
    %   - the MotorCAD.AppAutomation COM registration
    %   - the install locations in the Windows uninstall registry (any
    %     drive)
    %   - the usual installation folders (including AWP_ROOT* folders)
    % Several paths to the same file, and several installs of the same
    % version, are reported once.
    % The executable found can be passed to PyMotorCAD with
    % ansys.motorcad.core.set_motorcad_exe.

    % Copyright 2026 The MathWorks, Inc.

    candidates = strings(0,1);
    searched = strings(0,1);

    % 1) Environment variables of this MATLAB process
    exe = string(getenv('PYMOTORCAD_EXE'));
    searched(end+1,1) = "env PYMOTORCAD_EXE = " + describe(exe);
    candidates = [candidates; exe];

    for name = ["MOTORCAD_ACTIVEX", "MOTORCAD_AUTOMATION"]
        batchFile = string(getenv(name));
        searched(end+1,1) = "env " + name + " = " + describe(batchFile); %#ok<AGROW>
        candidates = [candidates; exeFromBatchFile(batchFile)]; %#ok<AGROW>
    end

    if ispc
        % 2) Persistent environment (set after MATLAB started)
        envKeys = { ...
            'HKEY_CURRENT_USER', 'Environment'; ...
            'HKEY_LOCAL_MACHINE', 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'};
        for k = 1:size(envKeys, 1)
            for name = ["MOTORCAD_ACTIVEX", "MOTORCAD_AUTOMATION", "PYMOTORCAD_EXE"]
                value = expandVariables(queryRegistry(envKeys{k,1}, envKeys{k,2}, char(name)));
                searched(end+1,1) = sprintf("registry %s\\%s\\%s = %s", envKeys{k,1}, envKeys{k,2}, name, describe(value)); %#ok<AGROW>
                if name ~= "PYMOTORCAD_EXE"
                    candidates = [candidates; exeFromBatchFile(value)]; %#ok<AGROW>
                else
                    candidates = [candidates; value]; %#ok<AGROW>
                end
            end
        end

        % 3) COM registration of the Motor-CAD automation server
        clsid = queryRegistry('HKEY_CLASSES_ROOT', 'MotorCAD.AppAutomation\CLSID', '');
        server = "";
        if clsid ~= ""
            server = queryRegistry('HKEY_CLASSES_ROOT', "CLSID\" + clsid + "\LocalServer32", '');
        end
        searched(end+1,1) = "registry HKEY_CLASSES_ROOT\MotorCAD.AppAutomation = " + describe(server);
        candidates = [candidates; exeFromCommandLine(server)];

        % 4) Install locations registered for uninstall
        [folders, icons] = uninstallLocations();
        searched(end+1,1) = sprintf("uninstall registry: %d Motor-CAD entries", numel(folders));
        candidates = [candidates; icons(arrayfun(@(f) isMotorCADExeName(fileName(f)), icons))];
        for f = folders'
            % A generic InstallLocation (C:\ or C:\Program Files) is
            % searched like the usual folders, with pruning
            found = searchFolder(f, 3, isempty(regexpi(f, 'motor', 'once')));
            searched(end+1,1) = sprintf("folder %s (%d found)", f, numel(found)); %#ok<AGROW>
            candidates = [candidates; found]; %#ok<AGROW>
        end

        % 5) Usual installation folders. Only subfolders whose names look
        % like a Motor-CAD or Ansys folder are searched, so that a full
        % Ansys installation is searched quickly.
        for root = installRoots()'
            found = searchFolder(root, 4, true);
            searched(end+1,1) = sprintf("folder %s (%d found)", root, numel(found)); %#ok<AGROW>
            candidates = [candidates; found]; %#ok<AGROW>
        end
    end

    % Keep existing files, remove duplicates, sort newest first
    candidates = strtrim(strip(candidates, '"'));
    candidates = candidates(candidates ~= "");
    candidates = candidates(arrayfun(@isfile, candidates));
    candidates = arrayfun(@canonicalPath, candidates);
    [~, iu] = unique(lower(candidates), 'stable');
    exes = candidates(sort(iu));
    if isempty(exes)
        exes = strings(0,1);
        return
    end
    keys = arrayfun(@versionKey, exes);
    dates = arrayfun(@fileDate, exes);
    [~, order] = sortrows([keys dates], [-1 -2]);
    exes = exes(order);
    keys = keys(order);
    % One executable per version (the most recent file of that version)
    isRepeat = false(size(exes));
    for k = 2:numel(exes)
        isRepeat(k) = keys(k) ~= 0 && any(keys(1:k-1) == keys(k));
    end
    exes = exes(~isRepeat);
end

function roots = installRoots()
    % Folders where Motor-CAD is usually installed
    roots = ["C:\ANSYS_Motor-CAD"; "C:\Motor-CAD"; "C:\ANSYS"; "C:\Program Files\ANSYS Inc"];
    for var = ["ProgramFiles", "ProgramFiles(x86)", "ProgramW6432"]
        pf = string(getenv(var));
        if pf ~= ""
            roots = [roots; fullfile(pf, "ANSYS Inc"); fullfile(pf, "ANSYS_Motor-CAD"); ...
                fullfile(pf, "Motor-CAD"); fullfile(pf, "Motor Design Ltd"); fullfile(pf, "AnsysEM")]; %#ok<AGROW>
        end
    end
    local = string(getenv('LOCALAPPDATA'));
    if local ~= ""
        roots = [roots; fullfile(local, "Programs")];
    end
    % AWP_ROOT251 and similar point to C:\Program Files\ANSYS Inc\v251
    [~, out] = system('set AWP_ROOT');
    vars = string(regexp(out, 'AWP_ROOT\w*(?==)', 'match'))';
    for v = vars'
        roots = [roots; string(getenv(v))]; %#ok<AGROW>
    end
    roots = roots(roots ~= "");
    roots = roots(arrayfun(@isfolder, roots));
    roots = arrayfun(@canonicalPath, roots);
    [~, iu] = unique(lower(roots), 'stable');
    roots = roots(sort(iu));
    % Drop folders inside another root (for example AWP_ROOT251 inside
    % C:\Program Files\ANSYS Inc): they are searched with it
    isInside = false(size(roots));
    for k = 1:numel(roots)
        others = roots([1:k-1, k+1:end]);
        isInside(k) = any(startsWith(lower(roots(k)), lower(others) + filesep));
    end
    roots = roots(~isInside);
end

function [folders, icons] = uninstallLocations()
    % InstallLocation folders and DisplayIcon files of the uninstall
    % entries whose DisplayName contains Motor-CAD
    folders = strings(0,1);
    icons = strings(0,1);
    bases = ["HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall", ...
             "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall", ...
             "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"];
    for base = bases
        [status, out] = system(sprintf('reg query "%s" /s /f "Motor" /d', base));
        if status ~= 0
            continue
        end
        keys = string(regexp(out, '^HKEY_\S[^\r\n]*', 'match', 'lineanchors'));
        for key = keys
            [rootName, subKey] = splitKey(key);
            name = queryRegistry(rootName, subKey, 'DisplayName');
            if isempty(regexpi(name, 'motor-?cad', 'once'))
                continue
            end
            folder = expandVariables(strip(queryRegistry(rootName, subKey, 'InstallLocation'), '"'));
            if folder ~= "" && isfolder(folder)
                folders(end+1,1) = folder; %#ok<AGROW>
            end
            icon = expandVariables(queryRegistry(rootName, subKey, 'DisplayIcon'));
            icon = strip(extractBefore(icon + ",", ","), '"');
            if icon ~= ""
                icons(end+1,1) = icon; %#ok<AGROW>
            end
        end
    end
end

function [rootName, subKey] = splitKey(key)
    parts = split(key, "\");
    rootName = parts(1);
    subKey = strjoin(parts(2:end), "\");
end

function value = expandVariables(value)
    % Expand %VAR% (registry values of type REG_EXPAND_SZ)
    value = string(value);
    for pass = 1:5 % nested variables, without looping forever
        names = unique(string(regexp(value, '%(\w[\w()]*)%', 'tokens')));
        names = names(arrayfun(@(n) getenv(n) ~= "", names));
        if isempty(names)
            break
        end
        for n = names(:)'
            value = replace(value, "%" + n + "%", getenv(n));
        end
    end
end

function p = canonicalPath(p)
    % Resolves "..", short (8.3) names, and letter case where possible
    try
        p = string(java.io.File(char(p)).getCanonicalPath());
    catch
        % No Java: keep the path as it is
    end
end

function name = fileName(file)
    [~, n, e] = fileparts(file);
    name = n + e;
end

function found = searchFolder(folder, depth, prune)
    % Motor-CAD executables in folder and its subfolders, depth levels
    % deep. With prune, only subfolders with names like Motor-CAD, Ansys,
    % v251, 2025_1_2, or bin are searched.
    found = strings(0,1);
    items = dir(folder);
    for k = 1:numel(items)
        it = items(k);
        if it.isdir
            if depth > 0 && ~startsWith(it.name, ".") && (~prune || isLikelyFolder(it.name))
                found = [found; searchFolder(fullfile(folder, it.name), depth - 1, prune)]; %#ok<AGROW>
            end
        elseif isMotorCADExeName(it.name)
            found(end+1,1) = fullfile(folder, it.name); %#ok<AGROW>
        end
    end
end

function tf = isLikelyFolder(name)
    tf = ~isempty(regexpi(name, 'motor|ansys|^v\d{3}$|^\d{4}|^\d+_\d+|^\d{2}R\d|^R20\d\d|^bin$|^win64$', 'once'));
end

function tf = isMotorCADExeName(name)
    % Motor-CAD.exe, MotorCAD.exe, Motor-CAD_2024_1_2.exe, ... but not
    % helper programs such as Motor-CAD_Updater.exe
    tf = ~isempty(regexpi(name, '^Motor-?CAD(_[\d_]+)?\.exe$', 'once'));
end

function exe = exeFromBatchFile(batchFile)
    % The MOTORCAD_ACTIVEX batch file has a line: call "<exe>" ...
    exe = strings(0,1);
    batchFile = strip(string(batchFile), '"');
    if batchFile == "" || ~isfile(batchFile)
        return
    end
    try
        lines = readlines(batchFile);
        for line = lines'
            tok = regexpi(line, '^\s*call\s+"([^"]+)"', 'tokens', 'once');
            if ~isempty(tok)
                exe = string(tok{1});
                return
            end
        end
    catch
    end
end

function exe = exeFromCommandLine(cmd)
    % "C:\...\Motor-CAD.exe" /automation  ->  C:\...\Motor-CAD.exe
    exe = strings(0,1);
    cmd = strtrim(string(cmd));
    if cmd == ""
        return
    end
    tok = regexp(cmd, '^"([^"]+)"', 'tokens', 'once');
    if isempty(tok)
        tok = regexpi(cmd, '^(.*?\.exe)', 'tokens', 'once');
    end
    if ~isempty(tok)
        exe = string(tok{1});
    end
end

function value = queryRegistry(root, key, name)
    value = "";
    try
        value = string(winqueryreg(char(root), char(key), char(name)));
    catch
    end
end

function key = versionKey(exe)
    % Sortable number from the version in the path: 2025_1_2, 2025R1,
    % 2025.1, or v251 (ANSYS Inc\v251). 0 if no version is found.
    key = 0;
    tok = regexp(exe, '(20\d\d)[_.R](\d+)(?:[_.](\d+))?', 'tokens');
    if ~isempty(tok)
        t = tok{end};
        patch = 0;
        if numel(t) > 2 && t{3} ~= ""
            patch = str2double(t{3});
        end
        key = str2double(t{1})*1e4 + str2double(t{2})*100 + patch;
        return
    end
    tok = regexp(exe, '[\\/]v(\d\d)(\d)[\\/]', 'tokens');
    if ~isempty(tok)
        key = (2000 + str2double(tok{end}{1}))*1e4 + str2double(tok{end}{2})*100;
    end
end

function d = fileDate(file)
    info = dir(file);
    d = info.datenum;
end

function s = describe(value)
    if value == ""
        s = "(not set)";
    else
        s = value;
    end
end
