function miniVideoEditor
%% 全局设置与默认常量 
app           = struct;    
selRow        = [];        
timelineFrames= {};        
app.fps       = 30;        
app.canvasH   = 600;       
app.canvasW   = 1200;      
app.items     = {};        
app.timerObj  = [];        
defaultDurClip = 3

%% 1. GUI
effectName = { ...
    '无','模糊进入','模糊转场','旋焦转场','运动模糊', ...
    '径向放射','竖向模糊','翻页模糊','分割旋转','渐变模糊','锐化','模糊退出'};

effectTag  = { ...
    'None','BlurIn','BlurTransition','ZoomBlur','MotionBlur', ...
    'RadialBlur','VerticalBlur','PageFlipBlur','SplitRotate','GradientBlur','Sharpen','BlurOut'};

ui = struct;
ui.fig  = uifigure('Name','Mini Video Editor','Position',[100 100 1060 620]);

% 主素材表
ui.tbl = uitable( ...
    'Parent',          ui.fig, ...
    'Position',        [10 80 650 530], ...
    'ColumnName',      {'素材','类型','开始(s)','持续时间(s)','进入特效','退场特效','转场特效','进入时长(s)','退场时长(s)','转场时长(s)'}, ...
    'ColumnWidth',     {140,60,70,70,90,90,90,70,70,70}, ...
    'ColumnEditable',  [false false true true true true true true true true], ...
    'ColumnFormat',{'char','char','numeric','numeric',effectName,...
                effectName,effectName,'numeric','numeric','numeric'}, ...
    'CellEditCallback',      @tableEdit, ...
    'CellSelectionCallback', @cellSel);
% 按钮区 
btnPos = [10 10 60 25];
ui.btnAdd   = uibutton(ui.fig,'push','Text','添加','Position',btnPos,'ButtonPushedFcn',@addItem);
btnPos(1)=80;
ui.btnDel   = uibutton(ui.fig,'push','Text','删除','Position',btnPos,'ButtonPushedFcn',@delItem);
btnPos(1)=150;
ui.btnUp    = uibutton(ui.fig,'push','Text','上移','Position',btnPos,'ButtonPushedFcn',@upItem);
btnPos(1)=220;
ui.btnDown  = uibutton(ui.fig,'push','Text','下移','Position',btnPos,'ButtonPushedFcn',@downItem);
btnPos(1)=300;
ui.btnExport= uibutton(ui.fig,'push','Text','导出','Position',btnPos,'ButtonPushedFcn',@exportVideo);
ui.btnPlay  = uibutton(ui.fig,'push','Text','预览', 'Position',[690 40 60 25],'ButtonPushedFcn',@playPreview);
ui.btnStop  = uibutton(ui.fig,'push','Text','停止', 'Position',[760 40 60 25],'ButtonPushedFcn',@stopPreview);
% 右侧预览
ui.ax = uiaxes(ui.fig,'Position',[670 80 380 530],'XTick',[],'YTick',[]);
axis(ui.ax,'off');
app.canvasW = ui.ax.Position(3);
% 好像没啥用
ui.lblDur = uilabel(ui.fig,'Text','特效时长 (s)','Position',[420 30 90 22]);
ui.sldDur = uislider(ui.fig,'Limits',[0.3 3],'Value',1, ...
                     'Position',[520 40 150 3],'ValueChangedFcn',@durChanged);

%%2. 初始化表格为空 
refreshTable();

%% 3. 内嵌回调函数 
%  预览按钮
    function playPreview(~,~)
        if isempty(app.items)
            uialert(ui.fig,"请先添加素材","提示"); return;
        end
    
        % --- 1. 预处理素材 (preprocessOne + 补黑) ---
        nItems = numel(app.items);
        preDat = cell(1,nItems);
        maxW   = 0;
        for k = 1:nItems
            [preDat{k}, w] = preprocessOne(app, app.items{k});
            maxW = max(maxW, w);
        end
        % 补黑 (根据 maxW)
        for k = 1:nItems
            for j=1:numel(preDat{k})
                img = preDat{k}{j};
                [~, w0, ~] = size(img);
                if w0 < maxW
                    c0 = floor((maxW - w0)/2)+1;
                    tmp = zeros(app.canvasH, maxW, 3, 'uint8');
                    tmp(:, c0:c0+w0-1, :) = img;
                    preDat{k}{j} = tmp;
                end
            end
        end
        app.canvasW = maxW;
    
        % --- 2. 构造时间线 ---
        timelineFrames = buildTimelineOverlap(app.items, preDat, ...
                                              app.fps, app.canvasH, app.canvasW);
    
        if isempty(timelineFrames)
            uialert(ui.fig,"没有可预览的帧","提示"); return;
        end
    
        % --- 3. 用定时器逐帧播放 ---
        if ~isempty(app.timerObj) && isvalid(app.timerObj)
            stop(app.timerObj); delete(app.timerObj);
        end
        frameIdx = 0;
        app.timerObj = timer( ...
            'ExecutionMode','fixedRate', ...
            'Period',1/app.fps, ...
            'TimerFcn', @(~,~) nextFrame() );
        start(app.timerObj);
    
        function nextFrame
            frameIdx = frameIdx + 1;
            if frameIdx > numel(timelineFrames)
                stop(app.timerObj); delete(app.timerObj);
                return;
            end
            imshow(timelineFrames{frameIdx}, 'Parent', ui.ax);
        end
    end

    function stopPreview(~,~)
        if ~isempty(app.timerObj) && isvalid(app.timerObj)
            stop(app.timerObj); delete(app.timerObj);
        end
    end   
    %-------------------------------------------------------
    function refreshTable
        % 把任何 string char，防止 uitable 拒绝
        ch = @(x) char(x);
    
        getCN = @(tag) effectName{ find(strcmp(tag,effectTag),1,'first') };
    
        if isempty(app.items)
            ui.tbl.Data = cell(0,10);
        else
            rows = cellfun(@(s){ ...
                    ch(s.name), ...                      % 1  文件名
                    ch(s.type), ...                      % 2  类型
                    s.startTime, ...                     % 3
                    s.duration, ...                      % 4
                    ch(getCN(s.inEff)), ...              % 5
                    ch(getCN(s.outEff)), ...             % 6
                    ch(getCN(s.transEff)), ...           % 7
                    s.durIn, s.durOut, s.durTrans }, ... % 8-10
                app.items,'UniformOutput',false);
    
            ui.tbl.Data = vertcat(rows{:});
        end
    end
    %-------------------------------------------------------
    function addItem(~,~)
        [files, path] = uigetfile( ...
            {'*.jpg;*.jpeg;*.png;*.bmp;*.tif;*.tiff;*.mp4;*.avi;*.mov','媒体文件'}, ...
            '选择图片或视频', 'MultiSelect','on');
        if isequal(files,0); return; end
        if ischar(files);    files = {files}; end   
    
        for f = files
            fullPath = fullfile(path,f{1});
            [~,~,ext] = fileparts(fullPath);  ext = lower(ext);
    
            if ismember(ext,{'.mp4','.avi','.mov'})
                typ = 'video';
            elseif ismember(ext,{'.jpg','.jpeg','.png','.bmp','.tif','.tiff'})
                typ = 'image';
            else
                warning('不支持格式 %s，已忽略。',ext);  continue;
            end
    
            % 计算起始时间 
            if isempty(app.items),  t0 = 0;
            else,                   t0 = app.items{end}.endTime;
            end
   
            try
                if strcmp(typ,'video')
                    vr  = VideoReader(fullPath);
                    dur = vr.Duration;
                else
                    dur = defaultDurClip;        
                end
    
                itm = struct( ...
                    'path',      fullPath, ...
                    'name',      f{1}, ...        % char
                    'type',      typ, ...
                    'startTime', t0, ...
                    'endTime',   t0 + dur, ...
                    'duration',  dur, ...
                    'inEff',     'None', ...
                    'outEff',    'None', ...
                    'transEff',  'None', ...
                    'durIn',     1, ...
                    'durOut',    1, ...
                    'durTrans',  1 );
    
                app.items{end+1} = itm;           
            catch ME
                warning('读取 %s 失败：%s，跳过。', fullPath, ME.message);
            end
        end
    
        adjustTimelines();   
    end

    %-------------------------------------------------------
    function delItem(~,~)
        if isprop(ui.tbl,'Selection')
            if isempty(ui.tbl.Selection), return; end
            idx = ui.tbl.Selection(1);
        else
            if isempty(ui.tbl.SelectedRows), return; end
            idx = ui.tbl.SelectedRows;
        end
        app.items(idx) = [];
        adjustTimelines();
        selRow = [];
        refreshTable();
    end

    %-------------------------------------------------------
    function upItem(~,~)
        if isempty(selRow) || selRow==1, return; end
        app.items([selRow-1 selRow]) = app.items([selRow selRow-1]);
        adjustTimelines();
        selRow = selRow-1;
        refreshTable();
    end

    function downItem(~,~)
        if isempty(selRow) || selRow==numel(app.items), return; end
        app.items([selRow selRow+1]) = app.items([selRow+1 selRow]);
        adjustTimelines();
        selRow = selRow+1;
        refreshTable();
    end    
    function cellSel(~,evt)
        if ~isempty(evt.Indices), selRow = evt.Indices(1); end
    end

    function tableEdit(~, evt)
        row = evt.Indices(1);     col = evt.Indices(2);     val = evt.NewData;
        itm = app.items{row};
    
        switch col
            case 3,  newStart = max(0,double(val));
                     d = newStart - itm.startTime;
                     itm.startTime = newStart;   itm.endTime = itm.endTime + d;
    
            case 4,  if strcmp(itm.type,'image')
                         newDur = max(0.1,double(val));
                         itm.duration = newDur;   
                         itm.endTime = itm.startTime+newDur;
                          app.items{row} = itm;
                          adjustTimelines();
                     else
                         uialert(ui.fig,'视频素材持续时间不可改','警告');
                     end
    
            case 5,  idx = find(strcmp(val,effectName),1);  itm.inEff  = effectTag{idx};
            case 6,  idx = find(strcmp(val,effectName),1);  itm.outEff = effectTag{idx};
            case 7,  idx = find(strcmp(val,effectName),1);  itm.transEff=effectTag{idx};
    
            case 8,  itm.durIn    = max(0,double(val));
            case 9,  itm.durOut   = max(0,double(val));
            case 10, itm.durTrans = max(0,double(val));
        end
    
        app.items{row} = itm;          % 写回
        recalcDerivedTimes(row);
        % if ismember(col,[7 10]), checkTransitionFeasible(row); end
        refreshTable();
    end

    %-------------------------------------------------------
    
    function durChanged(src, evt)
        if isempty(ui.tbl.Selection), return; end
        idx = ui.tbl.Selection(1);
        secs = evt.Value;
        itm = app.items{idx};
        itm.durIn = secs;
        itm.durOut = secs;
        itm.durTrans = secs;
        app.items{idx} = itm;
        recalcDerivedTimes(idx);
        checkTransitionFeasible(idx);
        refreshTable();
        uialert(ui.fig, sprintf('转场特效时长设为 %.1f 秒，将平均分配在前后素材各 %.1f 秒', secs, secs/2), '提示');
    end 

    function adjustTimelines
    if isempty(app.items), return; end
    t = 0;
    for k = 1:numel(app.items)
        itm = app.items{k};
        itm.startTime = t;
        itm.endTime = t + itm.duration;
        t = itm.endTime;
        app.items{k} = itm;
    end
    refreshTable();
end
  
    function exportVideo(~,~)
    % 导出视频按钮回调：
    % - 读取素材 → 时间线拼接 → 写入 MP4
    % - 帧为 uint8，边写边释放，节省内存
    
        if isempty(app.items)
            uialert(ui.fig, "请先添加素材", "提示"); return;
        end
    
        nItems = numel(app.items);
        preDat = cell(1, nItems); maxW = 0;
    
        % --- 预处理素材 ---
        for k = 1:nItems
            [preDat{k}, w] = preprocessOne(app, app.items{k});
            maxW = max(maxW, w);
        end
        app.canvasW = maxW;
    
        % --- 黑边补齐到统一宽度 ---
        for k = 1:nItems
            for j = 1:numel(preDat{k})
                img = preDat{k}{j};
                [~, w0, ~] = size(img);
                if w0 == maxW
                    continue;
                end
                c0 = floor((maxW - w0)/2) + 1;
                tmp = zeros(app.canvasH, maxW, 3, 'uint8');
                tmp(:, c0:c0+w0-1, :) = img;
                preDat{k}{j} = tmp;
            end
        end
    
        % --- 构建时间线 ---
        seq = buildTimelineOverlap(app.items, preDat, ...
                                   app.fps, app.canvasH, app.canvasW);
        if isempty(seq)
            uialert(ui.fig, "无帧可导出", "提示"); return;
        end
    
        % --- 选择保存路径 ---
        desktop = fullfile(char(java.lang.System.getProperty('user.home')), 'Desktop');
        [file, path] = uiputfile('output.mp4','保存视频为', desktop);
        if isequal(file,0), return; end
        vpath = fullfile(path, file);
    
        % --- 写入 MP4 ---
        vw = VideoWriter(vpath, 'MPEG-4');
        vw.FrameRate = app.fps;
        open(vw);
    
        for i = 1:numel(seq)
            frm = seq{i};
            if isa(frm, 'double'), frm = im2uint8(frm); end
            writeVideo(vw, frm);
            seq{i} = [];  % 释放帧内存
        end
        close(vw);
    
        uialert(ui.fig, "导出完成!", "OK");
    end


    function recalcDerivedTimes(idx)
        itm = app.items{idx};
        itm.inStartTime    = itm.startTime;
        itm.inEndTime      = itm.startTime + itm.durIn;
        itm.outEndTime     = itm.endTime;
        itm.outStartTime   = itm.endTime - itm.durOut;
        itm.transStartTime = itm.endTime - itm.durTrans/2;
        itm.transEndTime   = itm.endTime + itm.durTrans/2;
        app.items{idx} = itm;
    end


    % function checkTransitionFeasible(idx)
    %     if idx>=numel(app.items), return; end
    %     cur  = app.items{idx}; next = app.items{idx+1};
    %     availPrev = cur.outStartTime - cur.inEndTime;  
    %     availNext = next.inEndTime - next.startTime;   
    %     if cur.durTrans/2 > min(availPrev,availNext)
    %         uialert(ui.fig,'转场特效时长超过可用区间，已回滚','警告');
    %         % 简单回滚为 0.5*min(availPrev,availNext)
    %         cur.durTrans = 2*min(availPrev,availNext);
    %         app.items{idx} = cur; recalcDerivedTimes(idx);
    %     end
    % end
    function frames = effectRouter(A, B, nF, tag)
    
        if ~iscell(A), A = {A}; end
        if ~isempty(B) && ~iscell(B), B = {B}; end
    
        switch char(tag)

    %单输入特效三个
            case "BlurIn",        out = blurIn(A, nF);
            case "BlurOut",       out = blurOut(A, nF);
            case "Sharpen",       out = sharpenIn(A, nF);
    %双输入特效

            case "BlurTransition",out = blurTrans(A{end}, B{1}, nF);
            case "ZoomBlur",      out = zoomBlurTrans(A{end}, B{1}, nF);
            case "MotionBlur",    out = motionBlur(A{end}, B{1}, nF);
            case "RadialBlur",    out = radialBlurTrans(A{end}, B{1}, nF);
            case "VerticalBlur",  out = verticalBlurTrans(A{end}, B{1}, nF);
            case "PageFlipBlur",  out = pageFlipBlur(A{end}, B{1}, nF);
            case "SplitRotate",   out = splitRotateTrans(A{end}, B{1}, nF);
            case "GradientBlur",  out = gradientBlurTrans(A{end}, B{1}, nF);
            otherwise
                if nF <= numel(A)
                    out = A(1:nF);
                else
                    out = [A, repmat(A(end), 1, nF-numel(A))];
                end
    end

    out2   = ensureSize(out, app.canvasH, app.canvasW);   % 保证 H×W
    frames = cellfun(@im2uint8, out2, 'UniformOutput', false);
end

    function frames = blurIn(srcFrames, nF)
        if ~iscell(srcFrames), srcFrames={srcFrames}; end
        m = numel(srcFrames);
        frames = cell(1,nF);
        sigmaMax = 15;
    
        for k = 1:nF
            alpha = (k-1)/max(nF-1,1);
            sigma = max(0.01,sigmaMax*(1-alpha));
    
            idx   = min(k,m);
            frmD  = im2double(srcFrames{idx});           % 临时转 double
            outD  = imgaussfilt(frmD,sigma);
            frames{k} = im2uint8(outD);                  % 再压回 uint8
        end
    end

    
    function timelineFrames = buildTimelineOverlap(items, preDat, fps, H, W)
    
        nItems = numel(items);
        base   = cell(1, nItems);
    
        for k = 1:nItems
            itm   = items{k};
            A_all = preDat{k};        
            L     = numel(A_all);     
    
            if strcmp(itm.inEff, 'None'),  nIn  = 0;
            else,                          nIn  = round(itm.durIn  * fps);
            end
    
            if strcmp(itm.outEff,'None'),  nOut = 0;
            else,                          nOut = round(itm.durOut * fps);
            end
    
            nTot = round(itm.duration * fps);   % 素材总帧数（理论时长×fps）
            nMid = max(0, nTot - nIn - nOut);   
    
            
            idxInEnd    = min(nIn, L);           
            idxOutStart = max(L - nOut + 1, idxInEnd + 1);
            idxMidStart = idxInEnd + 1;
            idxMidEnd   = idxOutStart - 1;
    
            inSrc  = A_all(1 : idxInEnd);
            outSrc = A_all(idxOutStart : L);
            midRaw = A_all(idxMidStart : idxMidEnd);
    
            if numel(inSrc)  < nIn
                inSrc(end+1:nIn) = inSrc(end);
            end
            if numel(outSrc) < nOut
                outSrc(end+1:nOut) = outSrc(end);
            end
    
            if numel(midRaw) > nMid
                midSeq = midRaw(1 : nMid);
            else
                padCnt = nMid - numel(midRaw);
                if padCnt > 0
                    midSeq = [midRaw, repmat(midRaw(end), 1, padCnt)];
                else
                    midSeq = midRaw;
                end
            end
            inSeq  = effectRouter(inSrc,  [], nIn,  itm.inEff);
            outSeq = effectRouter(outSrc, [], nOut, itm.outEff);
    
            base{k} = [inSeq, midSeq, outSeq];
        end
    
        %首先把第1段放入时间线
        timelineFrames = base{1};
        % 从第2段开始按转场叠加
        for k = 1:(nItems - 1)
            itmA  = items{k};
            Bseq  = base{k+1};
            fStart = round(itmA.endTime * fps) - round(itmA.durTrans * fps / 2) + 1;
            fStart = max(1, fStart);  % <--- 避免出现 0 或负索引
    
            nTrans = round(itmA.durTrans * fps);
            if nTrans <= 0 || strcmp(itmA.transEff, 'None')
                if fStart > numel(timelineFrames)
                    timelineFrames = [timelineFrames, Bseq];
                else
                    timelineFrames = [ timelineFrames(1 : fStart - 1), ...
                                       Bseq, ...
                                       timelineFrames(fStart : end) ];
                end
                continue;
            end
    
            fEnd = fStart + nTrans - 1;
            if fEnd < fStart
                % durTrans太小或异常 → 直接拼接 Bseq
                timelineFrames = [timelineFrames, Bseq];
                continue;
            end
    
            A_last = base{k}{end};
            B_first= Bseq{1};
            trSeq  = effectRouter(A_last, B_first, nTrans, itmA.transEff);

            gap = fEnd - numel(timelineFrames);
            if gap > 0
                timelineFrames = [timelineFrames, repmat(Bseq(end), 1, gap)];
            end
    
            timelineFrames(fStart : fEnd) = trSeq;
        end
    
        timelineFrames = ensureSize(timelineFrames, H, W);
    
        lastEnd = round(items{end}.endTime * fps); 
        if numel(timelineFrames) > lastEnd
            timelineFrames = timelineFrames(1 : lastEnd);
        end
    end

    
end  % main function 结束

%% 私有函数 
%% 预处理一条素材：缩到固定高，返回帧 cell 与缩放后宽度
% function [frames, w] = preprocessOne(app, item)
%     H      = app.canvasH;
%     frames = {};
% 
%     try
%         switch item.type
%    
%             case 'image'               
%                 
%                 orient = 1;
%                 try
%                     info = imfinfo(item.path);
%                     if isfield(info,'Orientation'); orient = info.Orientation; end
%                 catch, end
% 
%                 img = im2double(imread(item.path));
%                 switch orient
%                     case 6, img = imrotate(img,-90);
%                     case 3, img = imrotate(img, 180);
%                     case 8, img = imrotate(img, 90);
%                 end
% 
%                 if ndims(img)~=3 || size(img,3)~=3
%                     warning('图片 %s 非 RGB，已替换为黑帧', item.path);
%                     img = zeros(H, round(H*16/9), 3);
%                 end
%                 scale  = H / size(img,1);
%                 frames = {imresize(img, scale, 'bicubic')};
% 
%             
%             case 'video'                  
%                 vr = VideoReader(item.path);
% 
%                 readStep = max(1, round(vr.FrameRate / app.fps));
%                 frames   = {};
%                 idx      = 0;
%                 while hasFrame(vr)
%                     frRaw = readFrame(vr);  idx = idx + 1;
%                     if mod(idx-1, readStep) ~= 0,  continue;  end
% 
%                     fr = im2double(frRaw);
%                     if ndims(fr)~=3 || size(fr,3)~=3
%                         warning('视频 %s 第 %d 帧非 RGB，已跳过', item.path, idx);
%                         continue;
%                     end
%                     fr = imresize(fr, H/size(fr,1), 'bicubic');
%                     frames{end+1} = fr;
%                 end
% 
%                 if isempty(frames)
%                     warning('视频 %s 无有效帧，已替换为黑帧', item.path);
%                     frames = {zeros(H, round(H*16/9), 3)};
%                 end
%         end
% 
%     catch ME
%         warning('处理素材 %s 出错：%s，已替换为黑帧', item.path, ME.message);
%         frames = {zeros(H, round(H*16/9), 3)};
%     end
% 
%     w = size(frames{1}, 2);
% end

%     frames : cell，
function [frames, w] = preprocessOne(app,item)
    H      = app.canvasH;
    frames = {};

    try
        switch item.type
            case 'image'
                img = im2double(imread(item.path));  
         
                img = im2uint8(img);                
                scale  = H/size(img,1);
                frames = {imresize(img,scale,'bicubic')};

            case 'video'
                vr = VideoReader(item.path);
                step = max(1,round(vr.FrameRate/app.fps));
                idx  = 0;
                while hasFrame(vr)
                    fr = readFrame(vr); idx = idx+1;
                    if mod(idx-1,step),  continue; end
                    fr = imresize(fr,H/size(fr,1),'bicubic');
                    frames{end+1} = fr;                
                end
                if isempty(frames)
                    frames = {zeros(H,round(H*16/9),3,'uint8')};
                end
        end
    catch ME
        warning('素材 %s 读取失败: %s',item.name, ME.message);
        frames = {zeros(H,round(H*16/9),3,'uint8')};
    end
    w = size(frames{1},2);
end

% 所有帧黑底居中到 H × Wmax 
function dataOut = padAllFrames(dataIn, H, Wmax)
    dataOut = dataIn;
    for k = 1:numel(dataIn)
        for j = 1:numel(dataIn{k})
            img = dataIn{k}{j};
            [~, w, ~] = size(img);
            c0 = floor((Wmax - w)/2) + 1;
            bg = zeros(H, Wmax, 3);
            bg(:, c0:c0+w-1, :) = img;
            dataOut{k}{j} = bg;
        end
    end
end

function out = centerPad(img,H,W)
% img中心裁剪 / 填充到 H×W
scale = H / size(img,1);
imgR  = imresize(img, scale, 'bicubic');   % 统一高度
[h, w, ~] = size(imgR);

out = zeros(H, W, 3);

if w <= W
    %情况 1：图宽不超过画布宽 → 左右居中填充 
    c0 = floor((W - w)/2) + 1;
    out(:, c0:c0+w-1, :) = imgR;
else
    %情况 2：图宽超过画布宽 → 居中裁掉多余部分 
    start = floor((w - W)/2) + 1;
    out(:, :, :) = imgR(:, start:start+W-1, :);
end
end
function frames = blurIn(srcFrames, nF)
    if ~iscell(srcFrames), srcFrames = {srcFrames}; end
    m = numel(srcFrames);  frames = cell(1,nF);  sigmaMax = 15;

    for k = 1:nF
        alpha = (k-1)/max(nF-1,1);       % 0→1
        sigma = max(0.01, sigmaMax*(1-alpha));

        idx = min(k,m);
        frm = im2double(srcFrames{idx});
        out = imgaussfilt(frm, sigma);
        frames{k} = im2uint8(out);
    end
end

function frames = blurTrans(A, B, nF)
    if nF < 1, frames={A}; return; end               
    frames = cell(1,nF);    A = im2double(A);  B = im2double(B);

    sigVec = linspace(0,12,nF);
    for k = 1:nF
        alpha  = (k-1)/(nF-1);
        sA = max(0.01,sigVec(k));        sB = max(0.01,sigVec(end-k+1));

        blurA = imgaussfilt(A,sA);
        blurB = imgaussfilt(B,sB);
        out   = (1-alpha)*blurA + alpha*blurB;
        frames{k} = im2uint8(out);
    end
end

function frames = zoomBlurTrans(A, B, nF)
    [h,w,~] = size(A);  frames = cell(1,nF);
    A = im2double(A);  B = im2double(B);

    for k = 1:nF
        alpha = (k-1)/(nF-1);
        scale = 1 + 0.5*alpha;
        tmp   = imresize(A, scale, 'bicubic');

        [hh,ww,~] = size(tmp);
        if hh>=h && ww>=w           % 裁剪中心
            r0 = floor((hh-h)/2)+1; c0 = floor((ww-w)/2)+1;
            bg = tmp(r0:r0+h-1, c0:c0+w-1, :);
        else                        % 填充
            bg = zeros(h,w,3);
            r0 = floor((h-hh)/2)+1; c0 = floor((w-ww)/2)+1;
            bg(r0:r0+hh-1, c0:c0+ww-1, :) = tmp;
        end
        out = (1-alpha)*bg + alpha*B;
        frames{k} = im2uint8(out);
    end
end

function frames = motionBlur(A, B, nF)
    if nF < 1, frames = {A}; return; end
    shiftMax = 40;    frames = cell(1,nF);
    A = im2double(A);  B = im2double(B);

    for k = 1:nF
        alpha = (k-1)/(nF-1);
        shift = round(shiftMax*alpha);
        moved = imtranslate(A,[shift 0],'FillValues',0);
        out   = (1-alpha)*moved + alpha*B;
        frames{k} = im2uint8(out);
    end
end


function frames = blurOut(srcFrames, nF)
    if ~iscell(srcFrames), srcFrames={srcFrames}; end
    m = numel(srcFrames);  frames = cell(1,nF);  sigmaMax = 15;

    for k = 1:nF
        alpha = (k-1)/max(nF-1,1);       % 0→1
        sigma = max(0.01, sigmaMax*alpha);

        idx = min(k,m);
        frm = im2double(srcFrames{idx});
        out = imgaussfilt(frm, sigma);
        frames{k} = im2uint8(out);
    end
end

function frames = sharpenIn(srcFrames, nF)
    if ~iscell(srcFrames), srcFrames={srcFrames}; end
    m = numel(srcFrames);  frames = cell(1,nF);
    kVal = 1.5;  sigma = 2;

    for k = 1:nF
        alpha = (k-1)/(nF-1);
        idx   = min(k,m);
        img   = im2double(srcFrames{idx});

        blur  = imgaussfilt(img, sigma);
        sharp = img + kVal*(img-blur);
        out   = (1-alpha)*blur + alpha*sharp;
        frames{k} = im2uint8(out);
    end
end
function frames = pageFlipBlur(A,B,nF)
    [h,w,~] = size(A);  frames = cell(1,nF);
    A = im2double(A);  B = im2double(B);  sigma0 = 12;

    for k = 1:nF
        a  = (k-1)/(nF-1);   ang = 180*a;
        sf = abs(cosd(ang)); curW = max(1, round(w*sf));

        cutA = imresize(A, [h curW], 'bicubic');
        blur = imgaussfilt(cutA, max(0.01, sigma0*(1-a)));

        out       = B;             
        out(:,1:curW,:) = blur;
        frames{k} = im2uint8(out);
    end
end

function frames = radialBlurTrans(A, B, nF)
% A, B : uint8 单帧
    if nF < 1, frames={A}; return; end
    frames = cell(1,nF);
    A = im2double(A);  B = im2double(B);

    [h,w,~] = size(A);
    [X,Y]   = meshgrid(1:w,1:h);
    cx      = w/2;  
    cy      = h/2;
    maxR    = sqrt((cx)^2 + (cy)^2);
    dist    = sqrt((X-cx).^2 + (Y-cy).^2)./maxR;

    sigmaMax= 80;   % 

    for k = 1:nF
        alpha = (k-1)/(nF-1);  
        sigA  = sigmaMax * alpha;      
        sigB  = sigmaMax * (1 - alpha);

        blurA = imgaussfilt(A, max(0.01, sigA));
        blurB = imgaussfilt(B, max(0.01, sigB));

        out   = (1-alpha)*blurA + alpha*blurB;
        frames{k} = im2uint8(out);
    end
end

function frames = gradientBlurTrans(A,B,nF)
    if nF<1, frames={A};return;end
    frames = cell(1,nF);  A = im2double(A);  B = im2double(B);
    sigmaMax = 15;

    for k = 1:nF
        a      = (k-1)/(nF-1);
        sigmaA = max(0.01,sigmaMax*(1-a));
        sigmaB = max(0.01,sigmaMax*a);

        blurA  = imgaussfilt(A,sigmaA);
        blurB  = imgaussfilt(B,sigmaB);
        out    = (1-a)*blurA + a*blurB;
        frames{k} = im2uint8(out);
    end
end



function frames = ensureSize(frames, H, W)
    for n = 1:numel(frames)
        if size(frames{n},1)~=H || size(frames{n},2)~=W
            tmp = centerPad(frames{n}, H, W);   % 将帧置于中央
            frames{n} = im2uint8(tmp);          % 保证 uint8
        end
    end
end

function frames = verticalBlurTrans(A, B, nF)


    if nF<1, frames = {A}; return; end
    frames = cell(1,nF);
    A = im2double(A);  B = im2double(B);

    [h,w,~] = size(A); 
    for k=1:nF
        alpha = (k-1)/(nF-1);
        scaleA = 1 + alpha;
        A_stretched = imresize(A, [h, round(w*scaleA)], 'bicubic');
        A_blurLevel = 15*alpha;  
        A_blurred   = imgaussfilt(A_stretched, max(0.01, A_blurLevel));
        A_canvas    = zeros(h,w,3);
        if size(A_blurred,2) >= w
     
            c0 = floor((size(A_blurred,2)-w)/2)+1;
            A_canvas = A_blurred(:, c0:c0+w-1, :);
        else

            diffW = w - size(A_blurred,2);
            c0 = floor(diffW/2)+1;
            A_canvas(:, c0:c0+size(A_blurred,2)-1,:) = A_blurred;
        end
        scaleB = 2 - alpha;
        B_stretched = imresize(B, [h, round(w*scaleB)], 'bicubic');
        B_blurLevel = 15*(1-alpha);
        B_blurred   = imgaussfilt(B_stretched, max(0.01,B_blurLevel));
        B_canvas    = zeros(h,w,3);
        if size(B_blurred,2) >= w
            c0 = floor((size(B_blurred,2)-w)/2)+1;
            B_canvas = B_blurred(:, c0:c0+w-1, :);
        else
            diffW = w - size(B_blurred,2);
            c0 = floor(diffW/2)+1;
            B_canvas(:, c0:c0+size(B_blurred,2)-1,:) = B_blurred;
        end

        %混合
        out = (1-alpha)*A_canvas + alpha*B_canvas;
        frames{k} = im2uint8(out);
    end
end

function frames = splitRotateTrans(A, B, nF)
    % 将画面分成5条薯条
    % 前90度:显示A带
    %  后90度:显示B带
     
        if nF<1, frames={A}; return; end
        frames = cell(1,nF);
    
        A = im2double(A);  B = im2double(B);
        [H,W,~] = size(A);
    
        stripCount = 5;
        stripW     = floor(W/stripCount);
    
        for k=1:nF
            alpha = (k-1)/(nF-1);
            angle = 180*alpha; 
    
            out   = zeros(H,W,3);  % 结果画布
    
            for s=1:stripCount
                cStart = (s-1)*stripW + 1;
                cEnd   = (s<stripCount) * s*stripW  + ...
                         (s==stripCount)* W;  % 最后一带到W
    
                A_part = A(:, cStart:cEnd, :);
                B_part = B(:, cStart:cEnd, :);
    
                % 旋转 
                rotA = imrotate(A_part, angle, 'bilinear','crop');
                rotB = imrotate(B_part, angle-180, 'bilinear','crop');
 
                patchW = cEnd - cStart + 1;
    
                patchA = zeros(H, patchW, 3);
                [ha,wa,~] = size(rotA);
                if ha>H || wa>patchW
                    % 剪
                    rr = floor((ha - H)/2)+1;
                    cc = floor((wa - patchW)/2)+1;
                    patchA = rotA(rr:rr+H-1, cc:cc+patchW-1, :);
                else
                    % 填
                    rr = floor((H - ha)/2)+1;
                    cc = floor((patchW - wa)/2)+1;
                    patchA(rr:rr+ha-1, cc:cc+wa-1, :) = rotA;
                end
    
                patchB = zeros(H, patchW, 3);
                [hb,wb,~] = size(rotB);
                if hb>H || wb>patchW
                    rr = floor((hb - H)/2)+1;
                    cc = floor((wb - patchW)/2)+1;
                    patchB = rotB(rr:rr+H-1, cc:cc+patchW-1, :);
                else
                    rr = floor((H - hb)/2)+1;
                    cc = floor((patchW - wb)/2)+1;
                    patchB(rr:rr+hb-1, cc:cc+wb-1, :) = rotB;
                end
              
                if angle<90
                    out(:, cStart:cEnd,:) = patchA;
                else
                    out(:, cStart:cEnd,:) = patchB;
                end
            end
    
            frames{k} = im2uint8(out);
        end
end


