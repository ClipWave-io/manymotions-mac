import Foundation
import MCP

enum ToolName: String, CaseIterable, Sendable {
    // Projects
    case manageProject = "manage_project"

    // Timelines
    case getTimeline = "get_timeline"
    case inspectTimeline = "inspect_timeline"
    case reviewEdit = "review_edit"
    case createTimeline = "create_timeline"
    case setActiveTimeline = "set_active_timeline"
    case manageMarkers = "manage_markers"
    case manageSnapshots = "manage_snapshots"
    case manageComments = "manage_comments"
    case setProjectSettings = "set_project_settings"
    case exportProject = "export_project"
    case manageExports = "manage_exports"

    // Media library
    case getMedia = "get_media"
    case inspectMedia = "inspect_media"
    case searchMedia = "search_media"
    case importMedia = "import_media"
    case captureFrame = "capture_frame"
    case organizeMedia = "organize_media"

    // Clips
    case manageTracks = "manage_tracks"
    case manageClipLinks = "manage_clip_links"
    case addClips = "add_clips"
    case insertClips = "insert_clips"
    case moveClips = "move_clips"
    case removeClips = "remove_clips"
    case splitClips = "split_clips"
    case rippleDeleteRanges = "ripple_delete_ranges"
    case swapClipMedia = "swap_clip_media"
    case setClipProperties = "set_clip_properties"
    case copyClipSettings = "copy_clip_settings"
    case setKeyframes = "set_keyframes"
    case editSpeed = "edit_speed"
    case applyMotion = "apply_motion"
    case addTransitions = "add_transitions"
    case manageMasks = "manage_masks"
    case subjectFront = "subject_front"
    case applyLayout = "apply_layout"
    case syncClips = "sync_clips"
    case undo = "undo"

    // Multicam
    case manageMulticam = "manage_multicam"
    case changeCam = "change_cam"
    case getMulticam = "get_multicam"

    // Transcript
    case getTranscript = "get_transcript"
    case removeWords = "remove_words"
    case removeSilence = "remove_silence"
    case detectBeats = "detect_beats"
    case detectScenes = "detect_scenes"

    // Text & captions
    case addTexts = "add_texts"
    case updateText = "update_text"
    case addCaptions = "add_captions"

    // Color & effects
    case applyColor = "apply_color"
    case applyEffect = "apply_effect"
    case inspectColor = "inspect_color"
    case denoiseAudio = "denoise_audio"

    // Generation
    case listModels = "list_models"
    case generateVideo = "generate_video"
    case generateImage = "generate_image"
    case generateAudio = "generate_audio"
    case upscaleMedia = "upscale_media"

    // Meta
    case sendFeedback = "send_feedback"
    case getAccount = "get_account"
    case manageAccount = "manage_account"
    case getUsage = "get_usage"

    // Library
    case getSkills = "get_skills"
    case saveSkill = "save_skill"
    case getMotionTemplates = "get_motion_templates"
    case applyMotionTemplate = "apply_motion_template"
    case checkLottie = "check_lottie"
    case getAssets = "get_assets"
    case manageAssets = "manage_assets"
    case searchVoices = "search_voices"

    // Debug
    case runAgentPrompt = "run_agent_prompt"
}

struct AgentTool: @unchecked Sendable {
    let name: ToolName
    let description: String
    let inputSchema: [String: Any]
}

enum ToolDefinitions {
    static let all: [AgentTool] = [
        AgentTool(
            name: .getTimeline,
            description: "Always call at the start of a session. Returns project settings (fps, resolution, totalFrames, durationSeconds), tracks with a stable trackId, their current index (what every trackIndex parameter takes), type, and clips, plus canGenerate (if false, generation/upscale tools will fail — tell the user to sign in to ManyMotions and subscribe before attempting them). Clip ids are accepted by clip mutation tools; trackId is accepted by manage_tracks.\n\nEvery clip occupies frames: [start, end) — timeline frames, end exclusive, duration = end − start. gaps on a track lists its empty [start, end) spans; no gaps key means contiguous. A video clip's linked audio partner is folded into it as audio: {id, track, …} carrying only what deviates (volumeDb, effects, differing trims); the partner is not repeated on its own track, which instead reports linkedClips (its folded count). Address the audio side by its nested id.\n\nFields equal to their defaults are omitted: mediaType 'video', sourceClipType = mediaType, speed 1, volumeDb 0, opacity 1, edgeRounding 0, edgeSoftness 0, trims/fades 0, identity transform/crop, default textStyle, track muted/hidden false. Text clips never report trims. Keyframe tracks that animate nothing are shown as what they are: identity tracks are dropped, constant ones appear as the static field (e.g. crop: {left: 0.31}). A graded clip carries `color` — its grade in apply_color's own vocabulary, pasteable to other clips via apply_color's color parameter. Other effects appear as effects: [{type, params}], the exact shape apply_effect accepts.\n\nCaption clips (sharing a captionGroupId) come back per track as captionGroups summaries: clipCount, frameRange, shared style, and a textPreview — individual caption clips and their ids are NOT listed. That summary is all you need to restyle (update_text with captionGroupId) or judge coverage; the spoken words live in get_transcript. Only when you must touch individual caption clips (retime one, delete one, fix one word's style), re-read with captionDetail:true — ideally windowed — to get [clipId, startFrame, endFrame, text] rows, capped at 200 per group. Caption clips whose properties deviate from the group always appear individually in clips.\n\nmarkers contains persistent review notes with markerId, name, comment, color, startFrame, endFrame, and durationFrames. Point markers have durationFrames 0; range markers use half-open [startFrame, endFrame). Windowed reads include only markers in or intersecting the window.",
            inputSchema: objectSchema(
                properties: [
                    "startFrame": ["type": "integer", "description": "Optional. Window start (inclusive); only clips intersecting [startFrame, endFrame) are returned. Omit both startFrame and endFrame for the whole timeline — never pass a zero-width window. Tracks report totalClips when the window hides some."],
                    "endFrame": ["type": "integer", "description": "Optional. Window end (exclusive); must be greater than startFrame. Omit for the whole timeline."],
                    "captionDetail": ["type": "boolean", "description": "Optional. true expands captionGroups into per-clip [clipId, startFrame, endFrame, text] rows. Combine with a window; only needed to edit individual caption clips."],
                ]
            )
        ),
        AgentTool(
            name: .inspectTimeline,
            description: "See the composited timeline — what the user actually sees in the preview at a given frame: all video tracks stacked with their transforms, opacity, crop, edge softness, edge rounding, and keyframes applied, plus text and caption overlays baked in. Use this to verify your edits landed (a PIP's position, a title's placement, layer order) — inspect_media shows the raw source asset, not the cut.\n\nFrames are project frames (from get_timeline). Pass a single startFrame for one composited frame; add endFrame to sample maxFrames evenly across [startFrame, endFrame) for a transition or sequence. Frames past content render black. Each image carries a 0–1 coordinate grid over the canvas (origin top-left) and its frame number burned into the top-left (f157). Metadata lists, per rendered frame, the clip ids visible on screen top-down (caption clips as their captionGroupId) — so what you see maps straight back to the clips to edit.",
            inputSchema: objectSchema(
                properties: [
                    "startFrame": ["type": "integer", "description": "Project frame to render (default 0). With no endFrame, a single frame is returned."],
                    "endFrame": ["type": "integer", "description": "Optional. Sample maxFrames evenly across [startFrame, endFrame) instead of one frame."],
                    "maxFrames": ["type": "integer", "description": "Frames to sample when endFrame is set (default 6, max 12)."],
                    "region": [
                        "type": "object",
                        "description": "Optional zoom rectangle in the grid's 0–1 coordinates (origin top-left; x, y is the top-left corner). Rendered from full-resolution pixels with its long edge at 512 px, so a small region comes back magnified; grid labels stay whole-picture coordinates. Must lie inside the picture, each side at least 0.01.",
                        "properties": [
                            "x": ["type": "number", "minimum": 0, "maximum": 1],
                            "y": ["type": "number", "minimum": 0, "maximum": 1],
                            "width": ["type": "number", "minimum": 0.01, "maximum": 1],
                            "height": ["type": "number", "minimum": 0.01, "maximum": 1],
                        ],
                        "required": ["x", "y", "width", "height"],
                    ],
                    "maskId": ["type": "string", "description": "Optional mask id from get_timeline. Tints only that mask's area in the rendered frames, without changing the project or the viewer."],
                ]
            )
        ),
        AgentTool(
            name: .reviewEdit,
            description: "Quality check of the finished cut, as a viewer sees it. Renders the composited timeline at the moments that usually go wrong (0.5 s for the hook, every title once settled and mid-entrance, plus even samples) and returns ONE annotated contact sheet (yellow = text boxes, green = captions, red = faces, magenta = hands and what they hold, cyan = salient objects, dashed = feed safe area) with measurements per text layer: box, contrast ratio against what is behind it, visible share of the letters (behind-subject titles), saliency under the box, share of a face covered, and share of the hands-and-held-object zone covered (the product being shown). Also reports the cut rhythm (shot lengths, cuts on the music's beats when detect_beats ran on it), black gaps, and the opening. `issues` lists concrete faults with a fix; `clearBands` gives the y centers where text covers the least. Call it before saying an edit is done, fix every issue, and call it again (at most twice).",
            inputSchema: objectSchema(
                properties: [
                    "startFrame": ["type": "integer", "description": "Optional window start (default 0)."],
                    "endFrame": ["type": "integer", "description": "Optional window end, exclusive (default the timeline end)."],
                    "maxFrames": ["type": "integer", "description": "Even samples added to the targeted frames (default 6; at most 12 frames in total)."],
                ]
            )
        ),
        AgentTool(
            name: .createTimeline,
            description: "Creates a timeline and switches to it — every read and edit tool now targets it. Without 'from', the new timeline is empty and inherits fps/resolution from the previously active one. With 'from', it's a full copy of that timeline — the versioning primitive: copy, then edit the copy (\"a tighter cut\", \"a 9:16 version\") while the original stays intact; every clip and track id in the copy is NEW, so re-read get_timeline before editing. Undoable.\n\nUse timelines to organize a project: alternate versions, sections assembled separately, or reusable groups. A timeline can be placed inside another as a single clip (add_clips with the timelineId as mediaRef); it then appears as a clip with mediaType 'sequence'.",
            inputSchema: objectSchema(
                properties: [
                    "name": ["type": "string", "description": "Optional display name. Defaults to 'Timeline N', or '<source> copy' when duplicating."],
                    "from": ["type": "string", "description": "Optional timelineId to duplicate instead of creating empty."],
                ]
            )
        ),
        AgentTool(
            name: .setActiveTimeline,
            description: "Switches the active timeline — the one every read and edit tool targets and the one the user sees. get_media lists the project's timelines (with timelineId). Always re-read get_timeline after switching; clip and track ids from the previous timeline are no longer valid targets.\n\nTo edit the contents of a nested timeline (a clip with mediaType 'sequence'), switch to its mediaRef.",
            inputSchema: objectSchema(
                properties: [
                    "timelineId": ["type": "string", "description": "Timeline id from get_media's timelines list (or a sequence clip's mediaRef)."],
                ],
                required: ["timelineId"]
            )
        ),
        AgentTool(
            name: .manageMarkers,
            description: "Creates, updates, or deletes one persistent timeline marker. A zero duration marks one frame; a positive duration is half-open. Status tracks the review workflow: open is awaiting work, review is ready for user approval, and resolved is accepted. Set review only after applying and verifying the requested edit. Set resolved only when the user explicitly approves or requests it.",
            inputSchema: objectSchema(
                properties: [
                    "action": ["type": "string", "enum": ["create", "update", "delete"]],
                    "markerId": ["type": "string", "description": "Required for update/delete. From get_timeline."],
                    "name": ["type": "string"],
                    "startFrame": ["type": "integer", "description": "Timeline frame."],
                    "durationFrames": ["type": "integer", "description": "0 for a point; positive for a range."],
                    "color": ["type": "string", "description": "#RGB, #RRGGBB, or #RRGGBBAA."],
                    "comment": ["type": "string"],
                    "status": ["type": "string", "enum": ["open", "review", "resolved"]],
                ],
                required: ["action"]
            )
        ),
        AgentTool(
            name: .detectScenes,
            description: "Find the shot changes baked into video footage: where a new shot starts inside a source file, with its transition (cut or dissolve) and a 0–1 confidence. Clip boundaries are not shot changes; read those from get_timeline. With mediaRef: that source's cuts in source seconds — use it to understand pre-edited footage shot by shot before placing it. Without mediaRef: the cuts visible on the timeline named by timelineId, each with the timeline frame where the new shot starts, the top-level clipId showing it, and its mediaRef and sourceSeconds. Only the main picture counts — the topmost visible clip that fills the frame — so cuts inside picture-in-picture insets or covered clips are not listed. Sources that couldn't be analyzed come back in skipped with a reason.\n\nUse it to split a clip at every shot (split_clips with each frame), note shots with manage_comments, pick B-roll moments, or time titles to shot changes; verify an ambiguous one with inspect_timeline near its frame. Detection runs on-device from frame-to-frame color histograms and is cached per source file, so the first call on a long video takes a while and later calls are fast. Read-only.",
            inputSchema: objectSchema(
                properties: [
                    "mediaRef": ["type": "string", "description": "Optional. Video asset id from get_media; returns that source's cuts instead of the timeline's."],
                    "timelineId": ["type": "string", "description": "Timeline id from get_media for timeline mode. Omit for the timeline open in the editor."],
                    "startFrame": ["type": "integer", "minimum": 0, "description": "Optional, timeline mode only. Only cuts with frame in [startFrame, endFrame)."],
                    "endFrame": ["type": "integer", "description": "Optional, timeline mode only. Exclusive end of the window."],
                ]
            )
        ),
        AgentTool(
            name: .getAccount,
            description: "Reads the user's ManyMotions account: status (signedIn, signedOut, loading, or unavailable), signInInProgress, the plans on offer {id, monthlyPriceUsd, monthlyCredits}, and topUpUsd {min, max}. When signed in it also returns email, plan (absent on the free plan), cancelsAtPeriodEnd, periodEnd, credits {remaining, spentThisPeriod}, canManageBilling, canTopUp, and upgradePlanIds (the plans manage_account can move to). Use it before generating when credits may be short, and after manage_account to see whether the user finished. Works with no project open.",
            inputSchema: objectSchema()
        ),
        AgentTool(
            name: .manageAccount,
            description: "Opens an account flow the user finishes, like the app's buttons. sign_in opens ManyMotions sign-in in the browser. upgrade opens checkout for a bigger plan named by a planId from get_account's upgradePlanIds. top_up opens credit checkout for a whole number of dollars and needs a paid plan. Status opened only means the page is open: nothing changes until the user completes it, so recheck get_account. Downgrades, cancellation, and sign-out aren't available here; point the user to Settings › Account. No-op statuses: alreadySignedIn, alreadyOnPlan, inProgress, loading.",
            inputSchema: objectSchema(
                properties: [
                    "action": ["type": "string", "enum": ["sign_in", "upgrade", "top_up"], "description": "Account flow to open."],
                    "planId": ["type": "string", "description": "upgrade only. A plan id from get_account's upgradePlanIds."],
                    "dollars": ["type": "integer", "description": "top_up only. Whole US dollars, within get_account's topUpUsd range."],
                ],
                required: ["action"]
            )
        ),
        AgentTool(
            name: .getUsage,
            description: "Reads the signed-in user's generation credit spending across this Mac's projects for one range: total and refunded credits, the generation count, a breakdown ranked by spend (by type, model id, or project), and the 25 most recent entries {kind, model, credits, createdAt, projectId, projectName}; refunds carry negative credits. Use it when the user asks what they spent or which model or project cost the most. Works with no project open.",
            inputSchema: objectSchema(
                properties: [
                    "range": ["type": "string", "enum": ["current_cycle", "previous_cycle", "last_7_days", "last_14_days", "last_30_days"], "description": "Optional. Default last_30_days. Billing-cycle ranges are refused until the server reports cycles."],
                    "groupBy": ["type": "string", "enum": ["type", "model", "project"], "description": "Optional. How breakdown groups spend. Default type."],
                ]
            )
        ),
        AgentTool(
            name: .manageComments,
            description: "Creates, updates, replies to, or deletes one review comment on a timeline or on a video or audio media item. Pass exactly one of timelineId or mediaRef to create. A timeline comment is anchored to a frame or frame range (startFrame, durationFrames) and appears in get_timeline's markers with its thread; a media comment is anchored in source time (startSeconds, durationSeconds), stays with the media wherever it is used, lands on the nearest source frame, and inspect_media returns it. The user sees comments as threads on the timeline ruler's markers and can send one to you with Send to Agent. A zero duration anchors one moment; a positive duration is a half-open range. Use reply to answer a comment or report what you changed: it appends to the thread under your name and takes only commentId and text. Never rewrite or delete a comment someone else wrote; update of text and delete are refused for those. Status is open or resolved: after applying and verifying a requested edit, reply saying what changed and leave the comment open for the user to accept; set resolved only when the user approves or asks for it. Comment edits are undoable.",
            inputSchema: objectSchema(
                properties: [
                    "action": ["type": "string", "enum": ["create", "update", "reply", "delete"]],
                    "commentId": ["type": "string", "description": "Required for update, reply, and delete. From get_timeline or inspect_media."],
                    "timelineId": ["type": "string", "description": "Timeline id from get_media, for a timeline comment."],
                    "mediaRef": ["type": "string", "description": "Asset id from get_media, to comment on that media instead of a timeline."],
                    "text": ["type": "string", "description": "Required for create and reply: the comment or reply text. For update, the new comment text (your own comments only). Never empty."],
                    "startFrame": ["type": "integer", "minimum": 0, "description": "Timeline comments: timeline frame."],
                    "durationFrames": ["type": "integer", "minimum": 0, "description": "Timeline comments: 0 for a point, positive for a range."],
                    "startSeconds": ["type": "number", "minimum": 0, "description": "Media comments: source time in seconds."],
                    "durationSeconds": ["type": "number", "minimum": 0, "description": "Media comments: 0 for a point, positive for a range."],
                    "status": ["type": "string", "enum": ["open", "resolved"]],
                ],
                required: ["action"]
            )
        ),
        AgentTool(
            name: .manageSnapshots,
            description: "Save, list, restore, or delete named snapshots of one timeline. A snapshot is a full copy of the timeline kept in the project file across sessions and shown to the user in the Timeline History popover, next to the automatic history recorded after each edit. Save one before a risky multi-step revision: if the attempt goes wrong, one restore rolls the whole timeline back, where undo reverts one call at a time and refuses once other work touched the timeline.\n\nRestore is a single undoable edit that returns its own actionId and never switches the user's tab; it keeps the timeline's id, but clip and track ids may change, so re-read get_timeline afterwards. Restore is refused when the user or another agent session edited the timeline after the snapshot was saved, naming who; ask the user before discarding their work. It reports alreadyRestored when the timeline already matches, and warns when the snapshot uses media that has since been removed (those clips come back offline). Delete only removes named snapshots you saved. Save and delete are not undoable. List returns the timeline's snapshots newest first — snapshotId, name (or the edit for automatic ones), author, createdAt — and restore accepts either kind.",
            inputSchema: objectSchema(
                properties: [
                    "action": ["type": "string", "enum": ["save", "list", "restore", "delete"]],
                    "name": ["type": "string", "maxLength": TimelineHistorySnapshot.maximumNameLength, "description": "Required for save. A short single-line name describing the version, e.g. 'Before color pass'."],
                    "snapshotId": ["type": "string", "description": "Required for restore and delete. From save or list."],
                    "timelineId": ["type": "string", "description": "Timeline id from get_media. Omit for the timeline open in the editor."],
                ],
                required: ["action"]
            )
        ),
        AgentTool(
            name: .setProjectSettings,
            description: "Change the project's frame rate, resolution, or aspect ratio. Pass fps, explicit width+height, aspectRatio, or quality. aspectRatio accepts presets or a custom width:height value and preserves the current short-edge resolution unless quality is also supplied. Explicit width/height can't be combined with aspectRatio or quality. The timeline's existing clips are re-fitted automatically: auto-fit transforms recalculate for the new canvas size, and all frame positions/durations rescale when fps changes. Undoable.",
            inputSchema: objectSchema(
                properties: [
                    "fps": ["type": "integer", "description": "Frame rate in frames per second. Common values: 24, 25, 30, 48, 50, 60."],
                    "width": ["type": "integer", "description": "Canvas width in pixels. Requires height for an exact resolution. Mutually exclusive with aspectRatio and quality."],
                    "height": ["type": "integer", "description": "Canvas height in pixels. Requires width for an exact resolution. Mutually exclusive with aspectRatio and quality."],
                    "aspectRatio": ["type": "string", "description": "Canvas aspect ratio as width:height, such as '16:9', '3:2', or '2.39:1'. Preserves the current short edge, or uses quality when supplied. Mutually exclusive with width/height."],
                    "quality": ["type": "string", "enum": ["720p", "1080p", "2K", "4K"], "description": "Resolution quality preset — scales the short edge to the target while preserving the current (or specified) aspect ratio."],
                    "outputColorSpace": ["type": "string", "enum": OutputColorSpace.allCases.map(\.rawValue), "description": "Delivery color space of the timeline: rec709 is SDR; rec2100_hlg and rec2100_pq are 1000-nit HDR. Export follows it: an HDR timeline renders 10-bit H.265 (default) or ProRes 422 HQ tagged BT.2020 with the HLG or PQ transfer, and refuses H.264. SDR clips, titles, and graphics keep SDR brightness."],
                ]
            )
        ),
        AgentTool(
            name: .exportProject,
            description: "Queues an export from the current project using the same modes as the Export dialog. mode defaults to video. video renders H.264, H.265, or ProRes; audio renders the timeline's audio mix only (volumes, fades, mutes applied) as AAC (.m4a, 256 kbps) or WAV (24-bit), 48 kHz stereo; xml writes XMEML timeline XML; fcpxml writes FCPXML; manymotions writes a self-contained .mmproj project package. For timeline interchange, pick the format by the target editor: Premiere Pro -> xml; DaVinci Resolve or Final Cut Pro -> fcpxml (fcpxml also carries text, transforms, crop, opacity, and keyframes that xml cannot). Video exports render edge softness and edge rounding, ManyMotions project exports preserve them, and xml/fcpxml interchange omits them. Omit outputPath to write a unique file to ~/Downloads. Existing direct outputPath files are overwritten by default to match the UI save flow; pass overwrite=false to refuse. Every mode returns status=started or status=queued with a jobId and destination path. Use manage_exports to check progress, warnings/results, or cancel by jobId; agent exports post a system notification on completion or failure.",
            inputSchema: objectSchema(
                properties: [
                    "mode": ["type": "string", "enum": ["video", "audio", "xml", "fcpxml", "manymotions", "palmier"], "description": "Optional. Default video. audio exports only the sound. Use xml for Premiere Pro, fcpxml for DaVinci Resolve or Final Cut Pro. manymotions (alias palmier) packages the whole project with every timeline."],
                    "audioFormat": ["type": "string", "enum": ["aac", "wav"], "description": "Audio mode only. Optional. Default aac."],
                    "codec": ["type": "string", "enum": ["H.264", "H.265", "ProRes", "ProRes 4444", "HEVC with Alpha", "AAC", "WAV"], "description": "Video and audio modes. Video takes H.264 (default; H.265 on an HDR timeline), H.265, ProRes, ProRes 4444, or HEVC with Alpha — HDR timelines export only as H.265 or ProRes. Audio takes AAC (default) or WAV. ProRes 4444 and HEVC with Alpha render a transparent background (.mov) — use them for cutouts and removed backgrounds."],
                    "resolution": ["type": "string", "enum": ["720p", "1080p", "2K", "4K", "Match Timeline"], "description": "Video mode only. Optional. Default Match Timeline."],
                    "outputPath": ["type": "string", "description": "Optional. Absolute destination path. If omitted, a unique project-named file is written to ~/Downloads. If no extension is provided, the mode's extension is appended."],
                    "overwrite": ["type": "boolean", "description": "Optional. Default true, matching the UI save flow. false refuses when outputPath already exists."],
                    "target": ["type": "string", "enum": ["premiere", "resolve", "fcp"], "description": "xml and fcpxml modes. The editor the file will be imported into, since editors read clip position, crop, and retimed in-points differently. xml is written for premiere (default); fcpxml takes resolve (default) or fcp."],
                    "bitDepth": ["type": "integer", "enum": [16, 24, 32], "description": "Audio mode with codec WAV only. Optional, default 24. 32 writes 32-bit float."],
                    "timelineId": ["type": "string", "description": "Optional. Timeline to export (from get_timeline's timelines list). Defaults to the active timeline. Not valid for manymotions mode, which packages every timeline."],
                ]
            )
        ),
        AgentTool(
            name: .manageExports,
            description: "Lists or cancels exports for the current project. action=list returns newest first with jobId, filename, path, status, progress percent, and any warnings/result. action=cancel requires the exact jobId returned by export_project or list; a waiting job is removed from the queue and an active job begins canceling. Cancel only when the user asks, or to undo an export just queued with incorrect settings. Never infer that an export is stuck from elapsed time alone.",
            inputSchema: objectSchema(
                properties: [
                    "action": ["type": "string", "enum": ["list", "cancel"]],
                    "jobId": ["type": "string", "description": "Required for cancel. Exact jobId from export_project or manage_exports list."],
                ],
                required: ["action"]
            )
        ),
        AgentTool(
            name: .getMedia,
            description: "The library inventory: media assets, folders, and timelines. Call before referencing any asset — every mediaRef in other tools comes from the asset ids returned here. Assets report name, type, durationSeconds, width/height/fps, hasAudio, folder path, and (for AI-generated assets) the generation prompt as a content hint. generationStatus appears only while an async generation/import is unresolved (preparing | generating | downloading | failed) — its absence means the asset is ready.\n\nFilters: ids (poll specific placeholders cheaply), folder (a path; includes subfolders), pending:true (only unresolved generations/imports). Filtered reads return just the matching assets; unfiltered reads also include folders (as paths) and timelines.",
            inputSchema: objectSchema(
                properties: [
                    "ids": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "Optional. Return only these asset ids — the cheap way to poll a generation placeholder.",
                    ],
                    "folder": ["type": "string", "description": "Optional folder path filter, e.g. 'B-roll/Sunset'. Includes subfolders."],
                    "pending": ["type": "boolean", "description": "Optional. true returns only assets with an unresolved generationStatus."],
                ]
            )
        ),
        AgentTool(
            name: .inspectMedia,
            description: "Look at a media asset before referencing or editing it. Images: the image plus dimensions and EXIF. Video: sample frames plus a transcription of the audio track. Audio: transcription. Lottie: frames sampled evenly across the animation (over gray), plus framerate and duration — use this to verify a Lottie you wrote looks and moves right. Sampled frames and stills overlay a 0–1 coordinate grid (origin top-left). Overview storyboards do not include the grid. Transcription is sentence-level segments — [text, start, end] tuples, capped at 400 — in source seconds, or project frames when clipId is set. When capped, pass the returned nextStartSeconds as startSeconds for the next page.\n\nLong media: pass overview=true for a one-image storyboard, read the segments, then re-call with startSeconds/endSeconds to zoom — windowed calls only transcribe that span, so they are fast.",
            inputSchema: objectSchema(
                properties: [
                    "skill": ["type": "string", "description": "A video, image, or audio file inside an installed skill, as 'skill:<skill-id>/<path>', instead of mediaRef."],
                    "asset": ["type": "string", "description": "An asset id from the shared Assets library, instead of mediaRef."],
                    "audio": ["type": "boolean", "description": "Video/audio. Whether to read the audio for sound analysis (speech, music, silence, other sounds over time) and transcription. Default true; false skips both."],
                    "media": ["type": "string", "enum": ["audio", "video"], "description": "Video/audio. Attach a compressed native audio or video excerpt of the window (at most 120 s) for models that take native media; narrow long media with startSeconds/endSeconds. With media 'video' and no frame options, still frames are skipped."],
                    "region": [
                        "type": "object",
                        "description": "Optional zoom rectangle in the grid's 0–1 coordinates (origin top-left; x, y is the top-left corner). Rendered from full-resolution pixels with its long edge at 512 px, so a small region comes back magnified; grid labels stay whole-picture coordinates. Must lie inside the picture, each side at least 0.01.",
                        "properties": [
                            "x": ["type": "number", "minimum": 0, "maximum": 1],
                            "y": ["type": "number", "minimum": 0, "maximum": 1],
                            "width": ["type": "number", "minimum": 0.01, "maximum": 1],
                            "height": ["type": "number", "minimum": 0.01, "maximum": 1],
                        ],
                        "required": ["x", "y", "width", "height"],
                    ],
                    "mediaRef": ["type": "string", "description": "Asset ID from get_media."],
                    "clipId": ["type": "string", "description": "Optional. A clip referencing this mediaRef; transcript times come back as project frames for that clip (out-of-range entries dropped)."],
                    "maxFrames": ["type": "integer", "description": "Video and Lottie. Sample frame count (default 6, max 12)."],
                    "startSeconds": ["type": "number", "description": "Video/audio. Source-time window start; scopes frames and transcription."],
                    "endSeconds": ["type": "number", "description": "Video/audio. Window end (default: asset duration)."],
                    "wordTimestamps": ["type": "boolean", "description": "Video/audio. Add word-level [text, start, end] tuples (capped at 10000 — most clips return all words at once; narrow with startSeconds/endSeconds only for very long media). Use for word-boundary edits like filler-word removal."],
                    "overview": ["type": "boolean", "description": "Video only. One storyboard grid of visually distinct, timestamped moments instead of frames — far more coverage per token; few tiles means static footage. maxFrames ignored."],
                    "language": ["type": "string", "description": "Optional BCP-47 language tag of the spoken audio (e.g. 'es', 'fr', 'ja', 'zh-Hans'). Defaults to the system language. Specify when the spoken language differs from the system locale — on-device models are language-specific and will produce garbled output if the wrong language is used."],
                ],
            )
        ),
        AgentTool(
            name: .searchMedia,
            description: "Search the media library by content: what's on screen (visual) and what's said (spoken). Visual matching is semantic and on-device — phrase the query like an image caption ('a wide shot of a harbor at sunset'), not keywords; covers videos and stills. A visual search automatically installs a missing on-device model. Spoken matching layers exact keywords over on-device semantic matching of transcript segments — quote the words said, or paraphrase them; transcripts are created automatically while indexing (and by inspect_media and add_captions), so coverage grows as indexing completes. The two groups rank independently and are never blended. Scores are uncalibrated — use them for ordering only.\n\nHits are source-second ranges (image hits have no time range). To place exactly that moment, pass [startSeconds, endSeconds] straight to add_clips as source — no unit conversion.\n\nAn `index` object appears only while it can explain missing results (status: indexing | downloadingModel | preparing | disabled | failed, with indexedAssets vs indexableAssets). modelDownloadProgress is 0...1 while downloading; modelDownloadError reports the current failure. When present, moments may be incomplete — report that instead of concluding the footage doesn't exist, and don't poll in a loop. No index key means visual search was complete. Spoken results work regardless.",
            inputSchema: objectSchema(
                properties: [
                    "query": ["type": "string", "description": "What to find. Visual: a caption-style scene description. Spoken: the words to match."],
                    "scope": ["type": "string", "enum": ["visual", "spoken", "both"], "description": "Optional. Default both."],
                    "mediaRef": ["type": "string", "description": "Optional. Restrict the search to one asset from get_media."],
                    "limit": ["type": "integer", "description": "Optional. Max hits per group (default 10, max 50)."],
                ],
                required: ["query"]
            )
        ),
        AgentTool(
            name: .importMedia,
            description: "Imports external media into the project's library — the bridge for assets coming from other MCP servers (stock libraries, music services, web search) or local files the user already has. The 'source' object must set exactly one of: url (HTTPS only — downloaded in the background, the dominant case; max 1 GB), path (absolute local file path — referenced in place and not copied into the project; may also be a directory, which is imported recursively, mirroring its subfolder structure as media folders), bytes (base64-encoded inline data — max ~15 MB of base64 ≈ 11 MB binary; use url/path for anything larger), or matte (a generated solid-color PNG). For url, type is inferred from the URL path's file extension unless source.mimeType is set as an override (needed for signed URLs whose path has no usable extension). For bytes, source.mimeType is required.\n\nSupported types and extensions: video (mov, mp4, m4v), audio (mp3, wav, aac, m4a, aiff, aifc, caf, flac), image (png, jpg, jpeg, tiff, heic), subtitle (srt, vtt — becomes a subtitle asset; place its cues as caption clips at their timecodes via add_captions subtitleMediaRef or a user drag onto the timeline; not placeable via add_clips). Anything else is rejected — the caller must transcode externally.\n\nURL imports run in the background and return {mediaRef, status:'downloading'} — poll get_media with ids:[mediaRef] until generationStatus clears, then the asset is usable in add_clips. Path, directory, bytes, and matte imports finish inline with status:'ready'. Costs nothing.",
            inputSchema: objectSchema(
                properties: [
                    "source": [
                        "type": "object",
                        "description": "Exactly one of url, path, bytes, matte, asset, or skill must be set. mimeType is required when bytes is set; for url it acts as a type-inference override.",
                        "properties": [
                            "asset": ["type": "string", "description": "Image, video, or audio asset id (its path) from get_assets. Referenced in place, not copied."],
                            "skill": ["type": "string", "description": "A template's ref from get_skills (imports its media files) or one file's ref from get_skills(id) files."],
                            "url": ["type": "string", "description": "HTTPS URL. Pre-signed URLs are fine but must not expire mid-download."],
                            "path": ["type": "string", "description": "Absolute local file or directory path, readable by the ManyMotions process. Files are referenced in place and must remain available. A directory is imported recursively and its folder structure is replicated as media folders."],
                            "bytes": ["type": "string", "description": "Base64-encoded media data. Prefer url or path for anything over ~10MB."],
                            "matte": [
                                "type": "object",
                                "description": "Generates a solid-color PNG matte instead of importing a file.",
                                "properties": [
                                    "hex": ["type": "string", "description": "Hex color, e.g. '#000000' or '#FFFFFF'."],
                                    "aspectRatio": [
                                        "type": "string",
                                        "enum": ["Project", "16:9", "9:16", "1:1", "4:3", "9:14", "2.4:1"],
                                        "description": "Defaults to Project (timeline resolution). Other values use the project's short edge.",
                                    ],
                                ],
                                "required": ["hex"],
                            ],
                            "mimeType": ["type": "string", "description": "Required when bytes is set. Optional override for url when its path has no usable extension (e.g. signed URLs). Accepted: video/mp4, video/quicktime, audio/mpeg, audio/wav, audio/aac, audio/mp4, image/png, image/jpeg, image/tiff, image/heic, application/x-subrip, text/vtt."],
                        ],
                    ],
                    "name": ["type": "string", "description": "Display name in the library. Defaults to the filename derived from url/path, or 'Imported asset' for bytes."],
                    "folder": ["type": "string", "description": "Optional destination folder path, e.g. 'B-roll/Sunset'. Created if missing. Omit for the project root."],
                ],
                required: ["source"]
            )
        ),
        AgentTool(
            name: .captureFrame,
            description: "Capture one video frame as a full-resolution PNG media asset. Use timelineFrame to capture the active timeline's final composited image, including transforms, crop, edge softness, edge rounding, color, effects, text, and captions. Use mediaRef with sourceSeconds to capture an unedited frame directly from a source video instead. Pass the asset's durationSeconds as sourceSeconds to capture its final decodable frame. Exactly one mode is allowed. The returned mediaRef is ready for add_clips, generate_video startFrameMediaRef/endFrameMediaRef, generate_image references, or inspect_media. Every call creates one new undoable media asset.",
            inputSchema: objectSchema(
                properties: [
                    "timelineFrame": ["type": "integer", "description": "Project frame in the active timeline. Use this alone for the composited timeline image."],
                    "mediaRef": ["type": "string", "description": "Video asset ID from get_media. Use with sourceSeconds for a raw source frame."],
                    "sourceSeconds": ["type": "number", "description": "Source time in seconds for mediaRef. May equal durationSeconds to select the final decodable frame."],
                    "name": ["type": "string", "description": "Optional media-library name for the captured PNG."],
                ]
            )
        ),
        AgentTool(
            name: .organizeMedia,
            description: "Reorganizes the library in one undoable action: create folders, move items into folders, rename items, delete items. An item is a media asset id (from get_media), a timelineId, or a folder path like 'B-roll/Sunset' — the tool tells them apart. Folders are always addressed by path, never by id; destination paths are created if missing. Arrays apply in order (createFolders, moves, renames, deletes), but item references resolve against the library as it was before the call — only 'into' destinations may name folders the same call creates.\n\nDeleting an asset also removes every clip referencing it (reported as clipsRemoved). Deleting a folder deletes its subfolders and assets; timelines inside move to the root instead. Deleting a timeline leaves nest clips referencing it rendering black (a warning reports how many); the last remaining timeline can't be deleted. Returns only what actually happened — createdFolders, moved, renamed, deleted, clipsRemoved, warnings.",
            inputSchema: objectSchema(
                properties: [
                    "createFolders": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "Folder paths to ensure exist, e.g. ['Hero shots/Takes']. Existing folders are left alone. Rarely needed — moves and generation 'folder' params create folders on their own.",
                    ],
                    "moves": [
                        "type": "array",
                        "description": "Each entry files items into one destination folder.",
                        "items": [
                            "type": "object",
                            "properties": [
                                "items": [
                                    "type": "array",
                                    "items": ["type": "string"],
                                    "description": "Asset ids, timeline ids, and/or folder paths to move.",
                                ],
                                "into": ["type": "string", "description": "Destination folder path; created if missing. Omit to move to the project root."],
                            ],
                            "required": ["items"],
                        ],
                    ],
                    "renames": [
                        "type": "array",
                        "items": [
                            "type": "object",
                            "properties": [
                                "item": ["type": "string", "description": "Asset id, timeline id, or folder path."],
                                "name": ["type": "string", "description": "New display name (a name, not a path — renaming never moves)."],
                            ],
                            "required": ["item", "name"],
                        ],
                    ],
                    "deletes": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "Asset ids, timeline ids, and/or folder paths to delete.",
                    ],
                ]
            )
        ),
        AgentTool(
            name: .addClips,
            description: "Places one or more media assets on the timeline as a single undoable action. Each entry's asset type must be compatible with its target track (video/image are interchangeable across video/image tracks; audio requires an audio track). When a video asset with audio is placed on a video track, a linked audio clip is automatically created on an audio track (an existing one if available, otherwise a new one). The whole batch is one undo step.\n\ntrackIndex is optional. Omit it on all entries and the tool auto-creates the needed tracks — one shared video track for visual entries (above existing visuals) and one shared audio track for audio entries (appended below existing audio, so linked dialogue on A1 stays put and music/VO land on A2+). To target existing tracks, set trackIndex on every entry. Mixing (some entries specify, others omit) is rejected — split into two calls.\n\nTracks work as layers: clips on the SAME track are sequential — if a new clip's range overlaps an existing clip on that track, the existing clip is trimmed/split/removed to make room, matching the UI's drag-onto-track overwrite behavior.\n\nNESTING: mediaRef may also be a timelineId — the timeline is placed as a single live nested clip (mediaType 'sequence'), with a linked audio clip when the child has audio. Duration defaults to the child's full length; source and endFrame work as for video. Cycles (a timeline containing itself) and empty timelines are rejected.",
            inputSchema: objectSchema(
                properties: [
                    "entries": [
                        "type": "array",
                        "description": "Clips to add. Each entry is validated up front; one bad entry rejects the whole call with no partial state.",
                        "items": [
                            "type": "object",
                            "properties": [
                                "mediaRef": ["type": "string", "description": "ID of the media asset from get_media"],
                                "trackIndex": ["type": "integer", "description": "Optional. Track index (0-based). Omit on every entry to auto-create one shared track per asset zone (video/audio)."],
                                "startFrame": ["type": "integer", "description": "Timeline frame position to place the clip (project frames)."],
                                "endFrame": ["type": "integer", "description": "Optional. Occupy timeline frames [startFrame, endFrame) — a gap from get_timeline copies straight in. For stills and frame-exact fills. Mutually exclusive with source."],
                                "source": ["type": "array", "items": ["type": "number"], "description": "Optional. [startSeconds, endSeconds] — which span of the source to use, in the source seconds search_media hits and inspect_media segments speak. For stills this is the display length in seconds. Omit both for the whole asset. Mutually exclusive with endFrame."],
                            ],
                            "required": ["mediaRef", "startFrame"],
                        ],
                    ],
                ],
                required: ["entries"]
            )
        ),
        AgentTool(
            name: .insertClips,
            description: "Inserts one or more media assets at a single point and RIPPLES: every clip at or after atFrame is pushed right to open a gap, so nothing is overwritten. This is the non-destructive counterpart to add_clips (which clears the landing region, trimming/splitting/removing whatever's there). Use insert_clips to splice footage in without losing existing clips; use add_clips to fill empty space or deliberately overwrite.\n\nEntries are laid end-to-end starting at atFrame on the target track (entry[0] at atFrame, entry[1] immediately after, ...). The push equals the sum of the entries' durations and is applied to the target track, every sync-locked track, AND the audio track any auto-created linked audio lands on — so a clip and its linked audio stay aligned. As in add_clips, a video asset with audio spawns a linked audio clip. One undoable action; one bad entry rejects the whole call with no partial state.\n\ntrackIndex is required — ripple needs an existing track to push. For placement into empty space, use add_clips.\n\nAs in add_clips, mediaRef may be a timelineId to splice in a nested timeline.",
            inputSchema: objectSchema(
                properties: [
                    "trackId": ["type": "string", "description": "Track to insert into and ripple, from get_timeline or a receipt."],
                    "atFrame": ["type": "integer", "description": "Timeline frame (project frames) where insertion begins. Every clip at or after this frame on rippled tracks shifts right by the total inserted duration."],
                    "entries": [
                        "type": "array",
                        "description": "Clips to insert, placed sequentially from atFrame. Validated up front; one bad entry rejects the whole call.",
                        "items": [
                            "type": "object",
                            "properties": [
                                "mediaRef": ["type": "string", "description": "ID of the media asset from get_media."],
                                "source": ["type": "array", "items": ["type": "number"], "description": "Optional. [startSeconds, endSeconds] — which span of the source to use, in source seconds; for stills, the display length. Omit for the whole asset. Mutually exclusive with durationFrames."],
                                "durationFrames": ["type": "integer", "description": "Optional. Exact length in project frames (entries stack end-to-end, so they have lengths, not positions). Mutually exclusive with source."],
                            ],
                            "required": ["mediaRef"],
                        ],
                    ],
                ],
                required: ["trackId", "atFrame", "entries"]
            )
        ),
        AgentTool(
            name: .moveClips,
            description: "Moves one or more clips to a new track and/or frame position. Single undoable action. Each move specifies the clip ID and at least one of toTrack (must be compatible with the clip's media type) and toFrame. Overlap on the destination is resolved as in add_clips (existing clips on the destination track are trimmed/split/removed). Linked partners follow the named clip: startFrame propagates as a delta to preserve l-cut / j-cut offsets; tracks stay with the named clip. Multicam clips must move as a whole group; partial group moves and camera lane changes are refused.",
            inputSchema: objectSchema(
                properties: [
                    "moves": [
                        "type": "array",
                        "description": "Per-clip move requests. At least one of toTrack or toFrame is required per entry.",
                        "items": [
                            "type": "object",
                            "properties": [
                                "clipId": ["type": "string", "description": "The clip ID to move."],
                                "toTrack": ["type": "integer", "description": "Destination track index (0-based). Omit to keep the clip on its current track."],
                                "toFrame": ["type": "integer", "description": "Destination start frame. Omit to keep the clip at its current start."],
                            ],
                            "required": ["clipId"],
                        ],
                    ],
                ],
                required: ["moves"]
            )
        ),
        AgentTool(
            name: .removeClips,
            description: "Removes one or more clips by ID as a single undoable action. Any clip that belongs to a link group (e.g. a video with its paired audio) takes its whole group with it, matching the UI's linked-delete behavior.",
            inputSchema: objectSchema(
                properties: [
                    "clipIds": [
                        "type": "array",
                        "description": "Clip IDs to remove.",
                        "items": ["type": "string"],
                    ],
                ],
                required: ["clipIds"]
            )
        ),
        AgentTool(
            name: .manageClipLinks,
            description: "Links or unlinks clips as one undoable action without moving, trimming, or aligning them. link merges the complete existing groups touched by clipIds and requires at least two clips of different media types. unlink accepts one or more members and dissolves each member's complete link group. Use unlink before independently trimming the audio or video side of a J-cut or L-cut; relink afterward when the clips should move together again.",
            inputSchema: objectSchema(
                properties: [
                    "action": [
                        "type": "string",
                        "enum": ["link", "unlink"],
                    ],
                    "clipIds": [
                        "type": "array",
                        "items": ["type": "string"],
                    ],
                ],
                required: ["action", "clipIds"]
            )
        ),
        AgentTool(
            name: .manageTracks,
            description: "Reorders, names, configures, or removes tracks in one undoable action. Prefer stable trackId selectors; numeric indexes use the order at call time. Index 0 renders on top, and reorder destinations must stay within the track's video/audio zone. Arrays run reorder → set → remove. User-authored names are returned separately from generated V1/A1 labels. Returns receipts and the resulting track order. Tracks holding multicam clips can't be removed or sync-unlocked.",
            inputSchema: objectSchema(
                properties: [
                    "reorder": [
                        "type": "array",
                        "description": "Moves, applied in order. Use to fix stacking, e.g. bring a PIP inset's track to index 0.",
                        "items": [
                            "type": "object",
                            "properties": [
                                "trackId": ["type": "string", "description": "Stable track ID from get_timeline."],
                                "index": ["type": "integer", "description": "Track to move (0-based, current order)."],
                                "to": ["type": "integer", "description": "Exact destination index in the same type zone."],
                            ],
                            "required": ["to"],
                        ],
                    ],
                    "set": [
                        "type": "array",
                        "items": [
                            "type": "object",
                            "properties": [
                                "trackId": ["type": "string", "description": "Stable track ID from get_timeline."],
                                "index": ["type": "integer", "description": "Track to change (0-based, current order)."],
                                "muted": ["type": "boolean", "description": "Silence/unsilence the track's audio."],
                                "hidden": ["type": "boolean", "description": "Exclude/include a video track in the render."],
                                "syncLocked": ["type": "boolean", "description": "Whether ripple edits shift this track along."],
                                "name": [
                                    "type": "string",
                                    "maxLength": TrackName.maximumLength,
                                    "description": "Prefer exactly one short word with no spaces. Avoid generic suffixes: use Main, Brand, Headline, Outro, Product, Dialogue, Music, SFX, Ambience, or Foley; not Main Video, Brand Text, Outro Video, or Audio Bed. Preserve an exact user-supplied name and pass an empty string to clear it.",
                                ],
                            ],
                        ],
                    ],
                    "remove": [
                        "type": "array",
                        "description": "Tracks to remove with all their clips. Prefer {trackId}; bare integers are legacy current indexes.",
                        "items": ["type": ["integer", "object"], "properties": ["trackId": ["type": "string"]]],
                    ],
                ]
            )
        ),
        AgentTool(
            name: .splitClips,
            description: "Splits clips into two at one or more cut points, all in a single undoable action. A split only inserts a boundary — it never trims media or moves clips, so unlike ripple_delete_ranges nothing shifts and there's no gap to close.\n\nTwo modes — pass exactly one:\n• splits: an array of {clipId, atFrame} (project frames). Use when you know the clip IDs.\n• trackIndex + frames: cut one track at the given project frames; each frame is matched to whichever clip on that track contains it. Pairs naturally with get_transcript / get_timeline project frames.\n\nEvery frame must fall strictly between a clip's start and end. Multiple cuts on the SAME clip are allowed — pass all the frames at once and each is resolved against the current sub-clips. Duplicate cut points are ignored. Linked audio/video partners are split at the same frame so A/V stays in sync, and the right halves are regrouped into their own link pair. One bad cut point rejects the whole call with no partial state.",
            inputSchema: objectSchema(
                properties: [
                    "splits": [
                        "type": "array",
                        "description": "Explicit cuts. Each item is {clipId, atFrame}.",
                        "items": objectSchema(
                            properties: [
                                "clipId": ["type": "string", "description": "The clip ID to split"],
                                "atFrame": ["type": "integer", "description": "Project frame to split at (strictly between clip start and end)"],
                            ],
                            required: ["clipId", "atFrame"]
                        ),
                    ],
                    "trackId": ["type": "string", "description": "Track to cut, from get_timeline (use with 'frames')."],
                    "frames": [
                        "type": "array",
                        "description": "Project frames to cut on trackIndex; each is matched to the clip containing it.",
                        "items": ["type": "integer"],
                    ],
                ],
                required: []
            )
        ),
        AgentTool(
            name: .rippleDeleteRanges,
            description: "Cuts one or more ranges out and closes the gaps in one undoable action — the fast path for filler-word/dead-air removal. Replaces hand-cranked split_clips → remove_clips → move_clips loops: pass every range at once.\n\nTwo modes — pass exactly one of clipId or trackIndex:\n• trackIndex (preferred for transcript-driven cuts): ranges are PROJECT frames and may span any number of clips on that track. get_transcript returns a clips array with nested words in project frames — collect every cut across the whole timeline and pass them in ONE call, no per-clip splitting and no re-reading the timeline between cuts. units must be 'frames'.\n• clipId: ranges are cut within that single clip only, clamped to its visible span. Allows units 'seconds' (source-media seconds, e.g. inspect_media WITHOUT a clipId or search_media hits); 'frames' = project frames. Use when you already have one clip's per-word timestamps.\n\nOverlapping ranges merge. Linked audio/video partners of every touched clip are cut on the same span so A/V stays in sync. Remaining clips shift left to close every gap; sync-locked tracks shift along to preserve alignment (their content isn't cut). Refuses without changing anything if a sync-locked track can't absorb the shift (e.g. it would move past frame 0). The refusal names the blocking track (e.g. \"V2\") — map it to its index via get_timeline and pass that index in ignoreSyncLockedTracks to cut anyway, leaving that track's clips in place. Returns the anchor track's post-cut layout (clip ids/frames) so you don't need to re-read.",
            inputSchema: objectSchema(
                properties: [
                    "trackId": ["type": "string", "description": "Cut project-frame ranges spanning every clip they cross on this track, in one call. From get_timeline or get_transcript. Mutually exclusive with clipId; requires units 'frames'."],
                    "clipId": ["type": "string", "description": "Cut ranges within this single clip only, clamped to its visible span. Mutually exclusive with trackId."],
                    "ranges": [
                        "type": "array",
                        "description": "Ranges to remove, each a [start, end] pair (end > start). In the unit given by 'units'.",
                        "items": ["type": "array", "items": ["type": "number"], "minItems": 2, "maxItems": 2],
                    ],
                    "units": ["type": "string", "enum": ["seconds", "frames"], "description": "Interpretation of range values. 'frames' (default) = project/timeline frames, matching get_transcript and inspect_media-with-clipId. 'seconds' = source-media seconds (clipId mode only)."],
                    "ignoreSyncLockedTrackIds": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "trackIds to exempt from sync-lock for this call only. Their clips stay put instead of shifting to close the gap. Use to get past a refusal naming a sync-locked overlay track when the cut does not touch that track's content.",
                    ],
                ],
                required: ["ranges"]
            )
        ),
        AgentTool(
            name: .swapClipMedia,
            description: "Replace a clip's source with another library asset while preserving its edit, timing, framing, effects, and keyframes. Linked video/audio clips that share the source are updated together. The replacement must have the same source type, contain audio when a linked audio clip needs it, and cover the current source range; extra tail remains available for trimming. Text, nested timeline, and multicam clips are refused; use change_cam for multicam.",
            inputSchema: objectSchema(
                properties: ["clipId": ["type": "string", "description": "Clip ID from get_timeline."],
                             "mediaRef": ["type": "string", "description": "Replacement asset ID from get_media."]],
                required: ["clipId", "mediaRef"]
            )
        ),
        AgentTool(
            name: .setClipProperties,
            description: "Apply the same generic clip property values to one or more clips in a single undoable action. Pass any combination of durationFrames, trimStartFrame, trimEndFrame, speed, volumeDb, opacity, fades, edgeRounding, edgeSoftness, transform, crop, or blendMode (video/image clips only). For text content, typography, captions, and text animation, use update_text.\n\nNOT for preview layout — split screen, picture-in-picture, grid, sidebar, and any multi-clip canvas arrangement belong to apply_layout, which sets transform and crop together. Do not use transform or crop here (or set_keyframes position/scale/crop) to build those layouts.\n\nAll values apply to every clip in clipIds; for per-clip differences, make separate calls. trimStartFrame/trimEndFrame are offsets from the source media, not the timeline. speed 1.0 is normal, <1.0 slows (clip gets longer on the timeline), >1.0 speeds up. volumeDb is −60 through +15 dB; 0 dB keeps source level and −60 dB is mute. opacity is 0.0–1.0. fadeInFrames/fadeOutFrames are clip-relative lengths; 0 clears that fade, and their sum must fit within the resulting clip duration. Fades multiply existing opacity or volume keyframes instead of replacing them: visual/text clips fade opacity, while audio clips fade gain. Fades are per-clip and don't propagate to linked media — include both the visual clip id and its nested audio.id from get_timeline to fade picture and sound together. edgeRounding and edgeSoftness are 0.0–1.0, where 1 reaches half the shorter visible edge. transform is for rare single-clip tweaks only — 0–1 normalized canvas coords, partial merge; rotation is clockwise degrees; flipHorizontal/flipVertical mirror across the axis.\n\nFor moves and start-frame changes, use move_clips. For animated values (keyframes), use set_keyframes — setting volumeDb, opacity, transform.rotation, or crop here clears any existing keyframe track on that property.\n\nTiming changes (durationFrames, trimStartFrame, trimEndFrame, speed) on a linked clip carry over to its linked partner so audio/video stay in sync — same as the timeline UI. Per-clip fields (volumeDb, opacity, fades, edgeRounding, edgeSoftness, transform, crop, blendMode) don't propagate. trim and speed are skipped for text partners.\n\nTiming fields (trims, durationFrames, speed) are refused on multicam clips — they would slip the clip out of sync; property fields stay editable, and angle changes go through change_cam.",
            inputSchema: objectSchema(
                properties: [
                    "clipIds": [
                        "type": "array",
                        "description": "Clip IDs to update. The property values below apply to every clip in this list.",
                        "items": ["type": "string"],
                    ],
                    "durationFrames": ["type": "integer", "description": "New duration in frames."],
                    "trimStartFrame": ["type": "integer", "description": "SOURCE-media offset, NOT a timeline frame: frames trimmed off the start of the source — measured in PROJECT frames (the timeline's fps, same units as startFrame/durationFrames; never the source's own fps). To turn a get_transcript project frame P into this clip's source offset, use trimStartFrame + (P − startFrame) × speed; setting trimStartFrame to that value makes the clip begin at P's source content."],
                    "trimEndFrame": ["type": "integer", "description": "SOURCE-media offset, NOT a timeline frame: frames trimmed off the end of the source, in PROJECT frames. Maps the same way as trimStartFrame via startFrame/speed."],
                    "speed": ["type": "number", "description": "Playback speed multiplier (default 1.0). >1 speeds up, <1 slows down. The clip's timeline length is rescaled to keep the same source content (2x speed → half the frames), unless you also pass durationFrames to set the length explicitly."],
                    "volumeDb": [
                        "type": "number",
                        "minimum": VolumeScale.floorDb,
                        "maximum": VolumeScale.ceilingDb,
                        "description": "Volume in decibels from −60 through +15. 0 dB keeps source level; −60 dB is mute. Clears existing volume keyframes.",
                    ],
                    "opacity": ["type": "number", "description": "Opacity 0.0-1.0. Clears any existing opacity keyframes."],
                    "fadeInFrames": ["type": "integer", "minimum": 0, "description": "Fade length from the clip's first frame. 0 clears it. Multiplies existing opacity/volume keyframes."],
                    "fadeOutFrames": ["type": "integer", "minimum": 0, "description": "Fade length ending at the clip's last frame. 0 clears it. fadeInFrames + fadeOutFrames must not exceed the resulting clip duration."],
                    "fadeInInterpolation": ["type": "string", "enum": ["linear", "smooth"], "description": "Curve for the fade in. Omit to keep the current curve."],
                    "fadeOutInterpolation": ["type": "string", "enum": ["linear", "smooth"], "description": "Curve for the fade out. Omit to keep the current curve."],
                    "edgeRounding": ["type": "number", "minimum": 0, "maximum": 1, "description": "Video, image, Lottie, and nested timeline clips only. Uniform edge rounding from 0 (square) to 1 (half the shorter visible edge)."],
                    "edgeSoftness": ["type": "number", "minimum": 0, "maximum": 1, "description": "Video, image, Lottie, and nested timeline clips only. Edge feathering from 0 (crisp) to 1 (half the shorter visible edge)."],
                    "transform": [
                        "type": "object",
                        "description": "Single-clip only — not for split screen, PIP, or grid (use apply_layout). Partial transform; omitted fields keep current values. Static rotation uses clockwise degrees and clears rotation keyframes.",
                        "properties": [
                            "centerX": ["type": "number"],
                            "centerY": ["type": "number"],
                            "width": ["type": "number"],
                            "height": ["type": "number"],
                            "rotation": ["type": "number", "description": "Clockwise degrees."],
                            "rotationX": ["type": "number", "minimum": Transform.tiltRotationRange.lowerBound, "maximum": Transform.tiltRotationRange.upperBound, "description": "Static perspective tilt around the X axis in degrees; positive tips the top edge away. Visual clips (video, image, text, nested). Clears tilt keyframes."],
                            "rotationY": ["type": "number", "minimum": Transform.tiltRotationRange.lowerBound, "maximum": Transform.tiltRotationRange.upperBound, "description": "Static perspective tilt around the Y axis in degrees; positive turns the right edge away. Clears tilt keyframes."],
                            "flipHorizontal": ["type": "boolean", "description": "Mirror across the vertical axis."],
                            "flipVertical": ["type": "boolean", "description": "Mirror across the horizontal axis."],
                        ],
                    ],
                    "crop": [
                        "type": "object",
                        "description": "Static source crop for video, image, Lottie, and nested timeline clips. Partial; omitted edges keep current values. Insets are 0–1 of the source (left/top/right/bottom). All zeros restore the full source. Clears crop keyframes. Not for split screen/PIP/grid — use apply_layout.",
                        "properties": [
                            "left": ["type": "number", "description": "Inset from the source left edge, 0–1."],
                            "top": ["type": "number", "description": "Inset from the source top edge, 0–1."],
                            "right": ["type": "number", "description": "Inset from the source right edge, 0–1."],
                            "bottom": ["type": "number", "description": "Inset from the source bottom edge, 0–1."],
                        ],
                    ],
                    "blendMode": [
                        "type": "string",
                        "enum": BlendMode.allCases.map(\.rawValue),
                        "description": "Video/image clips only. How the clip composites over the tracks below it (Premiere/Photoshop blend modes). 'normal' is the default (source-over) and clears any blend. Rejected on text/audio clips.",
                    ],
                ],
                required: ["clipIds"]
            )
        ),
        AgentTool(
            name: .copyClipSettings,
            description: "Copy one clip's static settings to one or more clips of the same media type in a single undoable action. Use for requests such as \"make these shots look like that one,\" \"use this title style,\" or \"give these audio clips the same treatment.\"\n\nChoose exactly one target mode. targetClipIds applies to an explicit list and refuses any mismatched media type. targetTrack selects every same-type clip on one stable trackId; add range [startFrame, endFrame) to limit it to clips intersecting that part of the timeline. Track mode excludes the source and mismatched clips, returns compact matched/changed/unchanged/incompatible counts instead of clip IDs, and refuses when no compatible clips match.\n\nVideo, image, Lottie, and nested-timeline clips copy transform, crop, opacity, edge rounding/softness, blend mode, and the complete effect stack including color. Text clips copy typography/style, text animation, fill mode, position, rotation, flips, opacity, and effects; target text, word timings, and caption membership stay intact, and the box is refit to the target content. Audio clips copy volume and effects, including denoise. Settings absent from the source clear the corresponding target setting.\n\nThis does NOT copy placement, duration, trims, speed, fades, top-level keyframes, media, links, caption groups, or multicam membership. Use set_clip_properties and set_keyframes for temporal changes. Linked audio is a separate audio clip: copy it explicitly using the nested audio.id from get_timeline.",
            inputSchema: objectSchema(
                properties: [
                    "sourceClipId": ["type": "string", "description": "Clip whose current static settings are copied."],
                    "targetClipIds": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "Explicit destination clips. Every target must have the same mediaType as the source. Use this or targetTrack, not both.",
                    ],
                    "targetTrack": objectSchema(
                        properties: [
                            "trackId": ["type": "string", "description": "Stable trackId from get_timeline."],
                            "range": [
                                "type": "array",
                                "items": ["type": "integer"],
                                "minItems": 2,
                                "maxItems": 2,
                                "description": "Optional [startFrame, endFrame) timeline range. Only intersecting clips are considered; omit for the whole track.",
                            ],
                        ],
                        required: ["trackId"]
                    ),
                ],
                required: ["sourceClipId"]
            )
        ),
        AgentTool(
            name: .setKeyframes,
            description: "Set animated keyframes on one property of one clip. Replaces the existing keyframe track for that property (pass an empty array to clear). Frames are CLIP-RELATIVE offsets (0 = first frame of the clip), so keyframes follow the clip when it moves. Rows are sorted by frame internally and the LAST row for any duplicate frame wins. Values must be finite numbers. Each row is `[frame, ...values, interp?]` where interp ∈ {linear, hold, smooth, easeIn, easeOut, overshoot} (default smooth); easing applies to the segment leaving that keyframe and overshoot passes the target before settling.\n\nProperties and their value layouts:\n  • volumeDb `[frame, decibels]` — −60 through +15 dB; 0 dB keeps source level and −60 dB is mute\n  • opacity `[frame, value]` — value 0.0–1.0\n  • rotation `[frame, degrees]` — clockwise degrees\n  • tilt `[frame, xDegrees, yDegrees]` — 3D perspective tilt (−89…89°): X tips the top edge away, Y turns the right edge away. Visual clips including video, images, text, and nested timelines.\n  • position `[frame, topLeftX, topLeftY]` — TOP-LEFT corner in 0–1 normalized canvas coords. NOT the center. (Default static transform centers a full-canvas clip, so top-left of the static is (0, 0); a centered half-size clip has top-left (0.25, 0.25).)\n  • scale `[frame, width, height]` — clip's normalized width and height in 0–1 canvas coords (1.0 = fills the canvas axis), NOT a scale factor. Text clips use this same track; use matching width/height ratios for uniform text scale.\n  • crop `[frame, top, right, bottom, left]` — animated side insets in 0–1 of the source media. Constant crop belongs on set_clip_properties.\n  • blur `[frame, radius]` — whole-layer Gaussian blur from 0–100 px; supported by visual clips including video, images, text, and nested timelines.\n\nMotion keyframes (position/scale/rotation/tilt) override the static `transform` value when active.",
            inputSchema: objectSchema(
                properties: [
                    "clipId": ["type": "string", "description": "The clip ID."],
                    "property": [
                        "type": "string",
                        "enum": ["volumeDb", "opacity", "rotation", "tilt", "position", "scale", "crop", "blur"],
                        "description": "Which property's keyframe track to set.",
                    ],
                    "keyframes": [
                        "type": "array",
                        "description": "Replacement keyframe rows. Empty array clears the track. Row shape depends on property — see tool description.",
                        "items": [
                            "type": "array",
                            "minItems": 2,
                            "prefixItems": [["type": "integer"]],
                            "items": ["anyOf": [
                                ["type": "number"],
                                ["type": "string", "enum": ["linear", "hold", "smooth", "easeIn", "easeOut", "overshoot"]],
                            ]],
                        ],
                    ],
                ],
                required: ["clipId", "property", "keyframes"]
            )
        ),
        AgentTool(
            name: .applyMotion,
            description: "Animate clips with a camera-move preset in one undoable action — for \"add a Ken Burns\", \"punch in on this line\", \"shake on the hit\", \"make the photo float\", or \"slide the title in\". Presets write ordinary keyframes on top of the clip's existing animation (keys inside the preset's window are replaced; animation outside it is kept), so the result stays editable with set_keyframes and the timeline keyframe lanes.\n\nken_burns: slow push-in with a gentle drift across the whole clip (direction sets the drift). punch_zoom: fast overshooting zoom-in at the clip start that holds, with a touch of motion blur. shake: damped impact shake from the clip start (position, rotation, scale). parallax_float: slow floating drift and slight overscan across the whole clip. glide_in: slides in from the opposite side of direction (default up) with ease-out, motion blur and a fade-in. glide_out: slides out toward direction (default down) at the end with ease-in, motion blur and a fade-out.\n\ndurationFrames sets the length of punch_zoom, shake, glide_in and glide_out (defaults 0.2 s, 0.6 s, 0.5 s); ken_burns and parallax_float always span the clip. intensity scales distances and zoom (0.25–2, default 1). Works on video, image, text, Lottie and nested-timeline clips; audio clips are skipped and reported. For transitions between two clips use add_transitions.",
            inputSchema: objectSchema(
                properties: [
                    "clipIds": ["type": "array", "items": ["type": "string"], "description": "Visual clip IDs."],
                    "preset": ["type": "string", "enum": ClipMotionPreset.allCases.map(\.rawValue)],
                    "intensity": ["type": "number", "minimum": 0.25, "maximum": 2, "description": "Default 1."],
                    "durationFrames": ["type": "integer", "minimum": 2, "description": "Preset length for punch_zoom, shake, glide_in, glide_out."],
                    "direction": ["type": "string", "enum": MotionDirection.allCases.map(\.rawValue), "description": "Drift (ken_burns) or travel (glide_in/glide_out) direction."],
                ],
                required: ["clipIds", "preset"]
            )
        ),
        AgentTool(
            name: .addTransitions,
            description: "Add motion transitions at hard cuts in one undoable action — for \"whip pan between these shots\", \"zoom transition\", \"blur into the next clip\", or \"spin transition\". Each cut names the OUTGOING clip; the incoming clip is the one that starts exactly at its end on the same track (otherwise the call is refused and nothing changes). The transition keys both clips around the cut: the outgoing clip accelerates out over the last half of durationFrames and the incoming clip decelerates in over the first half, so the cut lands at peak motion.\n\nwhip_pan: fast push toward direction (default left) with strong directional motion blur and slight overscan so no edges show. zoom: zooms through the cut with blur. blur: defocuses out and back in. spin: rotates 90° through the cut with zoom so corners stay covered (direction left/up spins counter-clockwise).\n\ndurationFrames is the total length around the cut (default 0.4 s, capped at half of each clip). intensity 0.25–2 (default 1). Transitions are ordinary keyframes on position, scale, rotation and blur — edit them with set_keyframes or undo.",
            inputSchema: objectSchema(
                properties: [
                    "cuts": [
                        "type": "array",
                        "description": "One entry per cut.",
                        "items": [
                            "type": "object",
                            "properties": [
                                "clipId": ["type": "string", "description": "Outgoing clip; the next clip must start at its end on the same track."],
                                "type": ["type": "string", "enum": ClipTransitionPreset.allCases.map(\.rawValue)],
                                "durationFrames": ["type": "integer", "minimum": 2],
                                "intensity": ["type": "number", "minimum": 0.25, "maximum": 2],
                                "direction": ["type": "string", "enum": MotionDirection.allCases.map(\.rawValue)],
                            ],
                            "required": ["clipId", "type"],
                        ],
                    ],
                ],
                required: ["cuts"]
            )
        ),
        AgentTool(
            name: .manageMasks,
            description: "Create, update, or delete a mask owned by a video or image clip — one undoable action per call. Masks select a region: by themselves they change nothing unless removesBackground is true (everything outside the clip's background-removing masks turns transparent) or an effect/grade targets them via apply_effect or apply_color maskTargets (e.g. blur only the background, brighten only a face).\n\nTypes: ellipse and rectangle take geometry {centerX, centerY, width, height, rotation}; linear takes {centerX, centerY, width, rotation} where width is the soft transition band and the kept side is above the center line before rotation (no height). Geometry is normalized to the clip's own source frame (0–1, top-left origin), not the canvas, so it follows the clip. keyframes [[clipRelativeFrame, centerX, centerY, width, height, rotation, interp?]] animate a shape.\n\nmagic: an on-device subject mask (Apple Vision) tracked through the clip — free, no credits. prompt is a comma-separated inclusion list of short noun phrases: people (\"person\", \"the woman\") mask people; \"subject\" or other objects mask the foreground subject. points [[x, y]] (0–1 of the source frame) pick specific people/objects at `frame` (timeline frame inside the clip; default the playhead when it is on the clip, else the clip start); direction forward/backward/both (default both) controls tracking from there. Tracking runs in the background: status (tracking with progress, ready, failed with error, pending) is on each mask in get_timeline; pass waitSeconds (≤300) to block until ready, e.g. before export. A background-removing magic mask hides the clip until tracking finishes.\n\nupdate changes name, enabled, inverted, feather (0–100 = softness up to a quarter of the shorter side), expansion (−50…50 px at 1080p, grows or shrinks the edge), opacity, removesBackground, geometry, or keyframes. On a magic mask, update with frame/direction/points re-tracks from that frame keeping frames outside the new pass, and strokes [{frame, points, radius 0.002–0.3 of frame height, erase}] paint into or erase from it; strokes follow the subject's motion to every tracked frame. type and prompt can't change — delete and create. For titles behind a person use subject_front.",
            inputSchema: objectSchema(
                properties: [
                    "projectId": ["type": "string"],
                    "timelineId": ["type": "string"],
                    "action": ["type": "string", "enum": ["create", "update", "delete"]],
                    "clipId": ["type": "string", "description": "Video or image clip that owns the mask."],
                    "maskId": ["type": "string", "description": "update and delete; ids are listed on clips in get_timeline."],
                    "type": ["type": "string", "enum": ["ellipse", "rectangle", "linear", "magic"], "description": "Required for create."],
                    "geometry": [
                        "type": "object",
                        "description": "Shape masks only, normalized to the clip's source frame.",
                        "properties": [
                            "centerX": ["type": "number"], "centerY": ["type": "number"],
                            "width": ["type": "number"],
                            "height": ["type": "number", "description": "Ellipse and rectangle only."],
                            "rotation": ["type": "number", "description": "Clockwise degrees."],
                        ],
                    ],
                    "prompt": ["type": "string", "description": "Magic create: comma-separated things to include, e.g. \"person\"."],
                    "engine": ["type": "string", "enum": ["device", "cloud"], "description": "Magic create. device (default, free) segments people and the foreground subject on this Mac. cloud segments any object the prompt names (\"red car, dog\") on the ManyMotions server, for video clips up to 60 s, charged per second of clip; use it when the prompt is not a person or main subject."],
                    "points": ["type": "array", "items": ["type": "array", "items": ["type": "number"]], "description": "Magic: up to 8 [x, y] seeds on the source frame."],
                    "frame": ["type": "integer", "description": "Magic: timeline frame inside the clip to seed or re-track from."],
                    "direction": ["type": "string", "enum": SubjectMask.Direction.allCases.map(\.rawValue)],
                    "feather": ["type": "number", "minimum": 0, "maximum": 100],
                    "expansion": ["type": "number", "minimum": -50, "maximum": 50],
                    "inverted": ["type": "boolean"],
                    "enabled": ["type": "boolean"],
                    "name": ["type": "string"],
                    "opacity": ["type": "number", "minimum": 0, "maximum": 1],
                    "removesBackground": ["type": "boolean", "description": "Keep only what this mask (and the clip's other background-removing masks) covers; the rest becomes transparent."],
                    "keyframes": ["type": "array", "items": ["type": "array"]],
                    "strokes": ["type": "array", "items": ["type": "object"]],
                    "waitSeconds": ["type": "number", "minimum": 0, "maximum": 300],
                ],
                required: ["action", "clipId"]
            )
        ),
        AgentTool(
            name: .subjectFront,
            description: "Put titles and graphics BEHIND a person or object — the \"text behind subject\" look — in one undoable action. Duplicates the clip onto a new top video track (trackIndex 0) keeping only the subject via a tracked Magic Mask cutout, linked to the original so moves and trims stay in sync. Every layer on the tracks between the cutout and the original (titles, stickers, shapes) then sits behind the subject while the original clip keeps the full background underneath. Typical flow: add_texts for a big title over the clip, then subject_front on the clip; or call subject_front first and pass add_texts a trackIndex below the cutout. Re-calling on the same clip re-raises the existing cutout to the top instead of making another. prompt/points/frame seed the mask like a manage_masks magic mask (default: every person, tracked both ways from the playhead or clip start); if the clip already has a cutout subject mask it is moved onto the duplicate. Tracking runs in the background — pass waitSeconds (up to 300) to block until the mask is ready before exporting. Video and image clips only. FCP/Premiere XML exports omit the cutout layer.",
            inputSchema: objectSchema(
                properties: [
                    "projectId": ["type": "string"],
                    "timelineId": ["type": "string"],
                    "clipId": ["type": "string", "description": "The clip whose subject goes in front."],
                    "prompt": ["type": "string", "description": "What to bring forward, e.g. \"person\" (default) or \"subject\"."],
                    "target": ["type": "string", "enum": SubjectMask.Target.allCases.map(\.rawValue)],
                    "points": ["type": "array", "items": ["type": "array", "items": ["type": "number"]]],
                    "frame": ["type": "integer"],
                    "waitSeconds": ["type": "number", "minimum": 0, "maximum": 300],
                ],
                required: ["clipId"]
            )
        ),
        AgentTool(
            name: .editSpeed,
            description: "Change one clip's playback speed as one atomic, undoable edit. This is the speed tool: use action uniform for a constant rate (\"2x\", \"slow it to half speed\"), curve for a speed ramp (\"ramp into the jump\", \"bullet time on the landing\"), or reset for normal 1x playback. The same curve drives preview, export, and the Inspector's speed graph.\n\nA curve is a complete list of points at 0–1 positions along the clip (the first exactly 0, the last exactly 1, strictly increasing). Give each point a joined rate, or rateBefore and rateAfter for an intentional abrupt change at that point. curveAfter shapes the change from this point to the next: smooth (default), linear, ease_in, or ease_out. preset applies a named curve instead of points (ramp_in, ramp_out, bullet_time, montage, hero, speed_up, slow_down). Inspect the footage first (inspect_media / inspect_timeline) to place points on the moments that matter.\n\nThe edit keeps the clip's visible source content: its length follows the new average rate, linked audio gets the same curve, and following clips ripple. It refuses multicam members that would slip out of sync, text, images, and nested timelines. smoothSlowMotion (video only) renders interpolated frames in the background so slowed footage plays smoothly. Re-read get_timeline to verify the clip's speedRamp and placement.",
            inputSchema: objectSchema(
                properties: [
                    "clipId": ["type": "string", "description": "Clip id from get_timeline. Linked media follows automatically."],
                    "action": ["type": "string", "enum": ["uniform", "curve", "reset"], "description": "Speed edit to perform."],
                    "rate": ["type": "number", "minimum": SpeedRamp.speedRange.lowerBound, "maximum": SpeedRamp.speedRange.upperBound, "description": "Required for uniform. Constant playback multiplier."],
                    "points": [
                        "type": "array",
                        "minItems": 2,
                        "description": "curve only: complete replacement point list.",
                        "items": objectSchema(
                            properties: [
                                "position": ["type": "number", "minimum": 0, "maximum": 1],
                                "rate": ["type": "number", "minimum": SpeedRamp.speedRange.lowerBound, "maximum": SpeedRamp.speedRange.upperBound, "description": "Joined rate. Use this or both split-rate fields."],
                                "rateBefore": ["type": "number", "minimum": SpeedRamp.speedRange.lowerBound, "maximum": SpeedRamp.speedRange.upperBound],
                                "rateAfter": ["type": "number", "minimum": SpeedRamp.speedRange.lowerBound, "maximum": SpeedRamp.speedRange.upperBound],
                                "curveAfter": ["type": "string", "enum": SpeedRamp.Curve.allCases.map(\.rawValue), "description": "Interpolation to the next point; default smooth. Omit on the final point."],
                            ],
                            required: ["position"]
                        ),
                    ],
                    "preset": ["type": "string", "enum": SpeedRampPreset.allCases.map(\.rawValue), "description": "curve only: a named curve instead of points."],
                    "smoothSlowMotion": ["type": "boolean", "description": "Video clips only. true renders interpolated frames for smooth slow motion; false plays original frames."],
                ],
                required: ["clipId", "action"]
            )
        ),
        AgentTool(
            name: .applyLayout,
            description: "Arrange multiple clips into a common multi-video layout (split screen, picture-in-picture, grid) in one undoable action — the fast path for composing several videos in one frame. Use this instead of hand-setting transforms and screenshot-checking alignment with inspect_timeline.\n\nYou pick a named layout and assign a clip to each of its slots; the tool computes every transform and crop so each clip FILLS its region edge-to-edge WITHOUT stretching — the source is cropped to the slot's shape (cover), like a layout template the videos are dropped into. Pass fit='fit' to letterbox the whole source inside its slot instead (no crop, may leave bars) — use only when the full frame must stay visible (e.g. a screen recording).\n\nThe crop is centered by default. When that chops off something important (a face cropped at the forehead, a subject off to one side), bias which part survives: 'anchor' is a coarse shortcut ('top' keeps the top, etc.), while anchorX/anchorY (0–1) give continuous control for in-between framing — e.g. anchorY 0.35 moves the crop only slightly toward the top, not all the way. To nudge framing after the fact, call apply_layout again with adjusted anchorX/anchorY (clipIds mode re-crops in place).\n\nTwo modes (don't mix across slots):\n• Place new clips: give each slot a 'mediaRef' (media asset from get_media, or a timelineId to nest) plus top-level startFrame (default 0) and endFrame. Creates one stacked video track per slot at that time range; for PIP the inset is placed on top automatically. Video and nested-timeline clips bring their linked audio.\n• Re-layout existing clips: give each slot 'clipIds' — one or more existing clips (video, image, or nested timeline / mediaType 'sequence'), all framed into that slot (handy when a track holds several sequential takes). Only transforms/crop change — timing and tracks are untouched (so existing track order decides stacking).\n\nEvery slot of the chosen layout must be filled. Layouts and their slot names:\n  • full — main\n  • side_by_side — left, right\n  • top_bottom — top, bottom\n  • pip_bottom_right / pip_bottom_left / pip_top_right / pip_top_left — main, inset\n  • grid_2x2 / grid_3x3 / grid_4x4 — equal cells named rNcN, counting from the TOP-LEFT: row 1 is the top row, column 1 is the left column. So r1c1 is top-left, a 3x3's middle is r2c2, and a 3x3's bottom-right is r3c3\n  • main_sidebar — main (70%), sidebar (30%)\n  • three_up — left, center, right (three vertical columns)\n  • three_stack — top, middle, bottom (three horizontal rows)",
            inputSchema: objectSchema(
                properties: [
                    "layout": [
                        "type": "string",
                        "enum": VideoLayout.allCases.map(\.rawValue),
                        "description": "Which layout template to apply.",
                    ],
                    "slots": [
                        "type": "array",
                        "description": "One entry per slot of the chosen layout. Each entry names a 'slot' and gives exactly one of 'mediaRef' (place a new clip) or 'clipIds' (re-layout existing clip(s) into that slot). Don't mix placement (mediaRef) with re-layout (clipIds) across slots.",
                        "items": objectSchema(
                            properties: [
                                "slot": ["type": "string", "description": "Slot name for the chosen layout (e.g. 'left', 'inset', or 'r1c1' for the top-left grid cell)."],
                                "mediaRef": ["type": "string", "description": "Asset ID from get_media, or a timelineId to nest as a sequence clip. Use this OR clipIds."],
                                "clipIds": [
                                    "type": "array",
                                    "items": ["type": "string"],
                                    "description": "Existing clip(s) to frame into this slot — video, image, or nested timeline (mediaType 'sequence'). Every listed clip gets this slot's transform/crop (pass one id for a single clip, or several when a track holds sequential takes). Use this OR mediaRef. Clips sharing a slot may sit on the same track; clips in DIFFERENT slots still must not overlap on one track.",
                                ],
                                "anchor": [
                                    "type": "string",
                                    "enum": ["center", "top", "bottom", "left", "right", "top_left", "top_right", "bottom_left", "bottom_right"],
                                    "description": "Coarse shortcut for which part of the source to keep when cover-cropping (default center). For in-between framing use anchorX/anchorY instead — the named values are just shortcuts for them.",
                                ],
                                "anchorX": ["type": "number", "description": "Fine horizontal framing, 0–1: 0 keeps the left edge, 0.5 centers (default), 1 keeps the right. Only affects slots cropped horizontally. Overrides anchor's x."],
                                "anchorY": ["type": "number", "description": "Fine vertical framing, 0–1: 0 keeps the top (e.g. a forehead), 0.5 centers (default), 1 keeps the bottom. Nudge by small amounts (e.g. 0.35) to move the crop gradually. Only affects slots cropped vertically. Overrides anchor's y."],
                            ],
                            required: ["slot"]
                        ),
                    ],
                    "startFrame": ["type": "integer", "description": "Placement mode only (mediaRef slots). Project frame where the layout begins. Default 0."],
                    "endFrame": ["type": "integer", "description": "Placement mode only (mediaRef slots). The placed clips occupy [startFrame, endFrame). Required when placing new clips."],
                    "fit": [
                        "type": "string",
                        "enum": [LayoutFit.fill.rawValue, LayoutFit.fit.rawValue],
                        "description": "How each clip fills its slot. 'fill' (default) covers the slot and center-crops the source (no stretch). 'fit' letterboxes the whole source inside the slot.",
                    ],
                    "motion": ["type": "string", "enum": LayoutMotion.allCases.map(\.rawValue), "description": "Animate into the layout (needs durationFrames). push (preferred): incoming slots travel in from direction while the kept slots compress from filling the frame; a PIP inset shrinks from full. slide: only incoming slots travel in (a PIP inset from off-canvas). overlay: incoming slots fade in. A single full clip swipes in from direction. Keys start at the first frame every slot shows content; later takes hold the finished layout. Results are ordinary keyframes."],
                    "direction": ["type": "string", "enum": LayoutMotion.Edge.allCases.map(\.rawValue), "description": "Edge the incoming slots enter from (default right for side-by-side splits, bottom for stacks). If every slot touches that edge, the left/top slot stays."],
                    "durationFrames": ["type": "integer", "minimum": 1, "description": "Length of the motion in project frames; required with motion."],
                ],
                required: ["layout", "slots"]
            )
        ),
        AgentTool(
            name: .syncClips,
            description: "Align one or more clips to a reference clip by shifting targets on the timeline — use for dual-system sound (camera + external audio) or multicam. Default mode 'auto' aligns by embedded source timecode when both files carry one (exact, confidence 1.0), falling back to audio cross-correlation otherwise (seeded by capture dates when present); force a method with mode. referenceClipId stays put unless a target would land before frame 0, in which case the whole group shifts right together (reported as shiftedFrames). Returns offsetFrames, confidence (0–1), and method (timecode|audio) per target; refuses weak audio matches. Refused on multicam clips — a group's members are already aligned by its sync maps (manage_multicam).",
            inputSchema: objectSchema(
                properties: [
                    "referenceClipId": ["type": "string", "description": "Clip the others align to. Stays put."],
                    "targetClipId": ["type": "string", "description": "Single clip to align. Use targetClipIds for several."],
                    "targetClipIds": ["type": "array", "items": ["type": "string"], "description": "Clips to align with the reference."],
                    "mode": ["type": "string", "enum": ["auto", "audio", "timecode"], "description": "auto (default): timecode when available, else audio. audio/timecode force that method."],
                    "searchWindowSeconds": ["type": "number", "description": "Optional max ± offset to search in seconds. Omit to search the full feasible overlap."],
                    "minConfidence": ["type": "number", "description": "Minimum audio correlation confidence 0–1 (default 0.5)."],
                ],
                required: ["referenceClipId"]
            )
        ),
        AgentTool(
            name: .manageMulticam,
            description: "Create or ungroup a multicam group. create syncs session media into ordinary stamped timeline clips: one program video track, one audio track per mic, and angle switches through change_cam. Use member kind angle for scratch-camera audio, mic for program audio, and both for a camera whose audio should play. Pin offsetSeconds when correlation cannot align a member. ungroup strips stamps and leaves clips in place.",
            inputSchema: objectSchema(
                properties: [
                    "create": objectSchema(
                        properties: [
                            "members": [
                                "type": "array",
                                "description": "Session source files, at least two.",
                                "items": objectSchema(
                                    properties: [
                                        "mediaRef": ["type": "string", "description": "Media asset id from get_media."],
                                        "kind": ["type": "string", "enum": ["angle", "mic", "both"], "description": "angle = camera scratch audio, mic = audio in the mix, both = camera plus program audio."],
                                        "angleLabel": ["type": "string", "description": "Handle used by change_cam. Default: file name."],
                                        "offsetSeconds": ["type": "number", "description": "Pin this member's group-clock offset instead of correlating."],
                                    ],
                                    required: ["mediaRef", "kind"]
                                ),
                            ],
                            "name": ["type": "string", "description": "Group name. Default: Multicam N."],
                            "master": ["type": "string", "description": "angleLabel or mediaRef whose audio clock defines the group. Default: first mic/both member."],
                            "startFrame": ["type": "integer", "description": "Timeline frame to place the group. Default: timeline end."],
                            "searchWindowSeconds": ["type": "number", "description": "Max ± audio sync search window, seconds (default 240)."],
                        ],
                        required: ["members"]
                    ),
                    "ungroup": objectSchema(
                        properties: [
                            "groupId": ["type": "string", "description": "Group to dissolve; its clips stay put, unstamped."],
                        ],
                        required: ["groupId"]
                    ),
                ]
            )
        ),
        AgentTool(
            name: .changeCam,
            description: "Switch a multicam group's camera angle over timeline frame ranges, full-frame or in a multi-angle layout. Batched entries are one undo step. Ranges where an angle was not recording clamp or skip. Returns switched count, optional clamps/skips/overlayClipIds, and program rows over the touched span.\n\nEach entry is EITHER {range, angle} — full-frame switch — or {range, layout, angles} — PiP/split/grid: angles fill the layout's slots in order (first = the full-frame program slot; fewer angles than slots leaves cells empty), extra angles land as synced overlay clips above the program. A later full-frame entry over the same range clears the layout. Overlay clips are ordinary group clips — restyle with set_clip_properties/apply_layout, remove with remove_clips.",
            inputSchema: objectSchema(
                properties: [
                    "groupId": ["type": "string", "description": "The multicam group (from manage_multicam create or get_timeline's multicamGroups). Or pass clipId."],
                    "clipId": ["type": "string", "description": "Any clip of the group on the active timeline."],
                    "entries": [
                        "type": "array",
                        "description": "Switches to apply, in order. Later entries win on overlap.",
                        "items": objectSchema(
                            properties: [
                                "range": ["type": "array", "items": ["type": "integer"], "description": "[startFrame, endFrame) in timeline frames."],
                                "angle": ["type": "string", "description": "angleLabel to show full-frame. Omit when using layout."],
                                "layout": [
                                    "type": "string",
                                    "enum": VideoLayout.allCases.filter { $0 != .full }.map(\.rawValue),
                                    "description": "Multi-angle layout. Grid cells are rNcN counting from the top-left (r1c1 is top-left, row 1 is the top row); shaped layouts name slots by role.",
                                ],
                                "angles": ["type": "array", "items": ["type": "string"], "description": "angleLabels in slot order for layout; [0] is the program slot."],
                            ],
                            required: ["range"]
                        ),
                    ],
                ],
                required: ["entries"]
            )
        ),
        AgentTool(
            name: .getMulticam,
            description: "Read a multicam group: members (angleLabel, kind, offsetSeconds, confidence, which is master), the current program cut as run-length [angle, startFrame, endFrame) rows in timeline frames, and the track indexes the group occupies. Use it to learn angle labels before change_cam, or to review the cut as one program instead of piecing it together from get_timeline's clips. Window long timelines with startFrame/endFrame.",
            inputSchema: objectSchema(
                properties: [
                    "groupId": ["type": "string", "description": "The multicam group id. Or pass clipId."],
                    "clipId": ["type": "string", "description": "Any clip of the group on the active timeline."],
                    "startFrame": ["type": "integer", "description": "Optional window start for program rows."],
                    "endFrame": ["type": "integer", "description": "Optional window end (exclusive)."],
                ]
            )
        ),
        AgentTool(
            name: .undo,
            description: "Reverts one of your own edits. Every edit that changes a timeline or the media library returns an actionId in its receipt; pass it here. A timeline edit can be reverted later as long as nothing else changed that timeline since; the revert is itself an edit with its own actionId, so it can be undone too. An edit that changed the media library or added or removed a timeline can be reverted only while it is still the project's latest action. Never reverts the user's edits or another agent session's: when the timeline changed since, the call is refused and you should fix forward with editing tools or restore a snapshot with manage_snapshots. Returns status undone, or alreadyUndone when it was already reverted (by you or by the user's Undo). It never switches the user's tab. Re-read get_timeline or get_transcript afterwards: ids and frames from the reverted edit may be stale.",
            inputSchema: objectSchema(
                properties: [
                    "actionId": ["type": "string", "description": "actionId from the receipt of the edit to revert. Omit to revert your most recent edit that is not yet reverted."],
                ]
            )
        ),
        AgentTool(
            name: .getTranscript,
            description: "Returns the spoken transcript of the CURRENT timeline in project frames — the post-edit caption track in one call. Unlike inspect_media (which transcribes one source asset in isolation, in source seconds), this walks every audio/video clip on the timeline, maps each word through that clip's trim/speed/position, and concatenates in timeline order. Deleted ranges are gone by construction, so after cuts this always reflects what's actually audible — no stale results, no per-clip frame math. Pass trackIndex to isolate one dialogue or multicam mic track; omit it to read every eligible timeline source (multicam defaults to its master mic). The app chooses cloud only when the signed-in account has enough credits for the uncached request; otherwise it uses local transcription and reports the resolved transcriptionSource in the response.\n\nReturns clips in timeline order, each with its words as compact [index, text, startFrame] rows (a word runs to the next word's start; the last word to its clip's end). Speakers, when identified, arrive as run-length turns: speakers = [[firstWordIndex, name], ...]. The index is a stable, 0-based position in the requested transcript; pass it straight to remove_words to cut that word (the intuitive path for text-based editing). Indices stay stable when paged with a window. Capped at 10000 words; page with startFrame/endFrame using nextStartFrame.\n\nFor comprehension rather than cutting — summarizing, finding a topic, take selection on long media — pass granularity='segments': sentence rows [firstWordIndex, text, start, end] at a fraction of the tokens, whose firstWordIndex jumps you back into word mode for the cut window.\n\nUse for transcript-driven edits (filler-word / dead-air removal, locating a quote, take selection) and to verify what remains after cutting. To cut, prefer remove_words (give it the indices); drop to ripple_delete_ranges only for non-word-aligned spans.",
            inputSchema: objectSchema(
                properties: [
                    "startFrame": ["type": "integer", "description": "Optional. Only return words ending after this project frame. Use with the returned nextStartFrame to page a long timeline."],
                    "endFrame": ["type": "integer", "description": "Optional. Only return words starting before this project frame."],
                    "clipId": ["type": "string", "description": "Scope the transcript to a single clip — returns only what that clip says, in project frames. Answers \"what's in clip X?\" without scanning the whole timeline."],
                    "trackId": ["type": "string", "description": "Scope transcription to one track from get_timeline, e.g. a dialogue or multicam mic lane. Mutually exclusive with clipId."],
                    "granularity": ["type": "string", "enum": ["words", "segments"], "description": "words (default) for cutting with remove_words; segments for cheap sentence-level reading — rows carry firstWordIndex to drill back into words."],
                    "language": ["type": "string", "description": "Optional BCP-47 speech language. Applies to local only; cloud auto-detects."],
                ]
            )
        ),
        AgentTool(
            name: .removeWords,
            description: "Cut speech by the word, Descript-style — the primary tool for text-based editing (filler words, flubbed sentences, dropped retakes, tightening a ramble). Pass words for precise get_transcript indices/ranges, or matches for exact filler tokens like \"um\" and \"uh\". This resolves them to frames, removes the surrounding pause so survivors don't end up double-spaced, merges adjacent removals, cuts linked A/V partners, and closes the gaps. You never deal in frame numbers — that's the whole point versus ripple_delete_ranges.\n\nWorkflow: call get_transcript, read it as prose, then pass the indices of the words to drop. Omit language by default; remove_words reuses the previous get_transcript provider and track selection so word indices stay aligned. Words across multiple clips on ONE track are handled in a single undoable action, and any linked A/V partner (e.g. the video paired with this audio) is cut automatically. Edit one track at a time: if your indices span multiple unlinked tracks (e.g. two separate mics), the call is refused — cut each track in its own call, or link the tracks into one unit first. After it runs, indices have shifted — re-read get_transcript before another remove_words.\n\nWhen to use which: words for selective edits after reading the transcript; matches for removing every exact filler token; ripple_delete_ranges only for spans that aren't word-aligned. Verify reworded retakes and sub-frame seam fragments against the word list, not a summary.",
            inputSchema: objectSchema(
                properties: [
                    "words": [
                        "type": "array",
                        "description": "Words to remove, by get_transcript index. Each element is either a single index (e.g. 42) or an inclusive [startIndex, endIndex] span (e.g. [12, 18]). Mutually exclusive with matches. Re-read after any edit.",
                        "items": ["type": ["integer", "array"]],
                    ],
                    "matches": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "Exact single-word tokens to remove everywhere, case-insensitive with surrounding punctuation ignored, e.g. [\"um\", \"uh\", \"hmm\"]. Mutually exclusive with words. Avoid broad words like \"like\" unless the user explicitly wants every occurrence removed.",
                    ],
                    "cutAggressiveness": [
                        "type": "string",
                        "enum": ["tight", "balanced", "loose"],
                        "description": "How much silence to leave between the words on either side of a cut. 'tight' butts them close (snappy, can feel clipped), 'balanced' (default) keeps a natural beat, 'loose' leaves more breathing room. The removed words' own frames always go regardless.",
                    ],
                    "language": ["type": "string", "description": "Optional BCP-47 speech language for local transcription. Omit to reuse the previous get_transcript language."],
                ],
                required: []
            )
        ),
        AgentTool(
            name: .removeSilence,
            description: "Remove dead air — quiet, speech-free sections — from the timeline's audio, ripple-closing the gaps. Sections come from on-device speech detection (the same spans marked red on waveforms): non-speech runs whose level sits well below the recording's own speech level, so music beds and loud ambience are never cut. Cuts linked A/V partners and honors sync lock; the whole pass is one undoable action.\n\nOmit clipIds to process the whole timeline, or pass clip IDs from get_timeline to process only those clips. A scoped selection must include audio from exactly one track, and all selected clips must share one track or belong to one linked A/V unit. By default, this uses the current Minimum Pause and Speech Padding controls. Pass either optional value as a one-shot override without changing those controls. Use this to tighten pacing (long pauses, dead space between takes) before or instead of word-level edits: remove_silence handles pauses, remove_words handles fillers and flubbed lines. No transcript needed. If it reports no dead air, speech analysis may still be running in the background — wait a moment and retry.",
            inputSchema: objectSchema(
                properties: [
                    "scope": [
                        "type": "string",
                        "enum": SilenceRemovalScope.allCases.map(\.rawValue),
                        "description": "Which silences may go, per clip: all (default), leading (before the first speech), trailing (after the last speech), or internal (pauses between speech).",
                    ],
                    "clipIds": [
                        "type": "array",
                        "items": ["type": "string"],
                        "minItems": 1,
                        "description": "Optional timeline clip IDs from get_timeline. Restricts removal to these clips; linked A/V partners are cut with them. Include audio clips from exactly one track, and select clips from one track or one link group. Omit to process the whole timeline.",
                    ],
                    "minimumPauseSeconds": [
                        "type": "number",
                        "minimum": SilenceRemovalSettings.minimumPauseRange.lowerBound,
                        "maximum": SilenceRemovalSettings.minimumPauseRange.upperBound,
                        "description": "Minimum quiet, speech-free pause to remove. Omit to use the current Minimum Pause control.",
                    ],
                    "speechPaddingSeconds": [
                        "type": "number",
                        "minimum": SilenceRemovalSettings.speechPaddingRange.lowerBound,
                        "maximum": SilenceRemovalSettings.speechPaddingRange.upperBound,
                        "description": "Audio to keep before and after detected speech. Omit to use the current Speech Padding control.",
                    ],
                ],
                required: []
            )
        ),
        AgentTool(
            name: .detectBeats,
            description: "Detect musical beats and downbeats in a media asset's audio, on-device. Returns beats and downbeats in SOURCE seconds (multiply by fps for frame values, same convention as search_media hits) plus estimated bpm. Downbeats mark bar starts — cut on downbeats for edits that land musically; beats are fine for faster montage rhythms.\n\nUse for beat-synced editing: snapping cuts to a music bed, building montages where clip boundaries hit the beat, or timing text/caption entrances to the bar. To place a cut at a beat B on a clip, the timeline frame is startFrame + (B × fps − trimStartFrame) / speed. Works on music; speech or ambience returns few or no beats. Runs locally — no subscription needed.",
            inputSchema: objectSchema(
                properties: [
                    "mediaRef": ["type": "string", "description": "Audio or video asset id from get_media."],
                    "startSeconds": ["type": "number", "description": "Optional. Return only beats at or after this source-media second. The whole file is analyzed once and cached; windowing trims the response, not the work."],
                    "endSeconds": ["type": "number", "description": "Optional. Return only beats at or before this source-media second."],
                ],
                required: ["mediaRef"]
            )
        ),
        AgentTool(
            name: .addTexts,
            description: "Adds text clips as timeline layers. Omit trackIndex on every entry to create one new top video track; otherwise set trackIndex on every entry. Text boxes auto-fit their content; transform optionally sets their alignment-relative horizontal anchor, vertical center, Z rotation, and static X/Y perspective tilt. Left-aligned text grows rightward from x, centered text grows around x, and right-aligned text grows leftward from x. Use style widthScale and heightScale to stretch glyphs. Use the nested style object for typography, outline, shadow, background, and whole-layer Gaussian blur. fillMode 'footage' stencils layers below through the letter shapes over a matte set by style.color; it defaults to black when color is omitted. 'inverted' renders white glyphs with Difference blending and ignores color, outline, shadow, and background while active. Animation presets — per line: popIn, slideUp, typewriter, bounce (drops in and bounces), elastic (springy scale), blurIn (defocus to sharp), glitch (RGB split with recurring bursts), flip (3D flip up), maskWipe (soft left-to-right reveal), countUp (numbers in the text count up from zero), strokeDraw (outlines draw on, then fill); per letter: splitLetters (letters pop up staggered), wave (letters ripple continuously); per word: wordReveal, wordSlide, highlightPop, highlightBlock, wordPunch (active word pops bigger in highlight color), karaoke (words fill with highlight color as timed). Use add_captions for spoken audio captions. Unknown fields are rejected.",
            inputSchema: objectSchema(
                properties: [
                    "entries": [
                        "type": "array",
                        "description": "Text clips to add.",
                        "items": [
                            "type": "object",
                            "properties": mergedProperties([
                                "trackIndex": ["type": "integer", "description": "Existing non-audio track. Omit on all entries to create a new top track."],
                                "startFrame": ["type": "integer", "description": "Timeline start frame."],
                                "endFrame": ["type": "integer", "description": "Occupy timeline frames [startFrame, endFrame) — copy a clip's frames pair to title exactly that span."],
                                "content": ["type": "string", "description": "Text. Supports \\n."],
                                "transform": [
                                    "type": "object",
                                    "description": "Optional position and rotation. Omitted x or y uses the default centered position. Size always auto-fits the text.",
                                    "properties": textTransformProperties(),
                                ],
                            ], textStyleProperties(detailed: false), [
                                "animation": ["type": "string", "enum": TextAnimation.Preset.agentValues, "description": "Animation preset; off clears."],
                                "highlightColor": ["type": "string", "description": "Active-word hex."],
                                "preset": ["type": "string", "enum": CaptionStylePreset.allCases.map(\.rawValue), "description": "Caption look: sets typography, animation (effect, delivery, highlight), words per caption, lines, and position together. regular is the clean default. Send style, transform, maxWords, or lines in the same call to adjust it. Set only when the user asks for a caption style."],
                                "fillMode": ["type": "string", "enum": TextFillMode.allCases.map(\.rawValue), "description": "color = solid typography (default). footage = stencil layers below through the letter shapes over a matte set by style.color, defaulting to black when color is omitted. inverted = white Difference-blended glyphs; color, outline, shadow, and background are ignored while active."],
                            ]),
                            "required": ["startFrame", "endFrame", "content"],
                        ],
                    ],
                    "behindSubjectClipId": ["type": "string", "description": "Behind-subject preset: after placing the texts, cut out the person in this video/image clip onto a new top track (same as subject_front) so the texts sit behind them."],
                ],
                required: ["entries"]
            )
        ),
        AgentTool(
            name: .updateText,
            description: "Updates text clips or a captionGroupId. The nested style object is a partial patch: omitted values stay unchanged. Use it for typography, color, outline, shadow, background, and whole-layer Gaussian blur. style.blur is measured in 1080p canvas pixels, scales with output resolution, and 0 removes it; setting it clears blur keyframes. Use style widthScale and heightScale to stretch glyphs. fillMode 'footage' stencils layers below through the glyphs over a matte set by style.color; entering it defaults to black when color is omitted. 'inverted' renders white glyphs with Difference blending and ignores color, outline, shadow, and background while active. Content and layout-affecting style changes auto-fit the box while preserving its alignment-relative x anchor. transform can reposition, rotate, or apply static X/Y perspective tilt without changing its size. Static Z rotation uses clockwise degrees and clears rotation keyframes. Unknown fields are rejected.",
            inputSchema: objectSchema(
                properties: mergedProperties([
                    "clipIds": [
                        "type": "array",
                        "items": ["type": "string"],
                        "description": "Text clip IDs. Optional if captionGroupId is given.",
                    ],
                    "captionGroupId": ["type": "string", "description": "Caption group id from get_timeline."],
                    "content": ["type": "string", "description": "Replacement text. Supports \\n."],
                    "transform": [
                        "type": "object",
                        "description": "Partial position and rotation; omitted fields keep current values. Size remains auto-fit.",
                        "properties": textTransformProperties(),
                    ],
                ], textStyleProperties(detailed: true), [
                    "animation": ["type": "string", "enum": TextAnimation.Preset.agentValues, "description": "Animation preset; off clears."],
                    "highlightColor": ["type": "string", "description": "Active-word hex."],
                    "preset": ["type": "string", "enum": CaptionStylePreset.allCases.map(\.rawValue), "description": "Caption look: sets typography, animation (effect, delivery, highlight), words per caption, lines, and position together. regular is the clean default. Send style, transform, maxWords, or lines in the same call to adjust it. Set only when the user asks for a caption style."],
                    "fillMode": ["type": "string", "enum": TextFillMode.allCases.map(\.rawValue), "description": "color = solid typography. footage = stencil layers below through the letter shapes over a matte set by style.color, defaulting to black when entering without color. inverted = white Difference-blended glyphs; color, outline, shadow, and background are ignored while active."],
                    "effect": ["type": "string", "enum": ["default"] + TextAnimation.Effect.allCases.map(\.rawValue), "description": "How text arrives; delivery chooses whether the whole clip, each line, or each word arrives this way. pop scales up from small, punchIn settles from oversized, blurIn sharpens from a blur, fromLeft/fromRight slide in, typewriter types characters and ignores delivery and highlight. Without words it sets the clip's effect and clears word effects; with words it overrides just those words (not none or typewriter), and default makes them follow the clip again."],
                    "delivery": ["type": "string", "enum": TextAnimation.Delivery.allCases.map(\.rawValue), "description": "Which unit arrives as one piece: clip = all at once; line = each line in turn; word = each word at its spoken time (spread evenly without a transcript). Whole clip only."],
                    "highlight": ["type": "string", "enum": TextAnimation.Highlight.allCases.map(\.rawValue), "description": "How the word being spoken stands out: color tints it, block draws a box behind it, karaoke sweeps it and keeps spoken words lit. Color from highlightColor. Combines with any effect except typewriter. Whole clip only."],
                    "animationEnabled": ["type": "boolean", "description": "The Inspector's Animation switch. false stops the clip animating but keeps the settings so true restores them; true starts a fade when there is nothing to restore. Whole clip only."],
                    "words": ["type": "array", "items": ["type": "integer", "minimum": 0], "description": "Scopes style (color, fontSize, background.color), effect, and opacity to these 0-based word indices — whitespace-separated words of the content — for emphasis such as one keyword larger, in an accent color, boxed, or faded. Omit to edit the whole clip. Every index must exist in every targeted clip; use clipIds for individual captions. fontSize stays within 0.25×–4× of the clip's."],
                    "opacity": ["type": "number", "minimum": 0, "maximum": 1, "description": "Opacity of the listed words, multiplied by the clip's own opacity; 1 follows the clip. Requires words."],
                ]),
                required: []
            )
        ),
        AgentTool(
            name: .addCaptions,
            description: "Transcribes spoken audio and creates caption text clips on their own track. Style, animation, and transform are optional overrides: omit them ALL for the app's clean default captions (plain white Helvetica, lower-third) — do not invent fonts, colors, outlines, backgrounds, blur, or animations the user didn't ask for. style.blur adds whole-layer Gaussian blur. Pass trackIndex to caption one dialogue or multicam mic track; omit it to automatically choose the timeline track with the most speech. The app uses cloud only when the signed-in account has enough credits for the uncached request; otherwise it uses local transcription. Cloud auto-detects language. Per-word animations are timed from the transcript. Alternatively, pass subtitleMediaRef (a subtitle asset from import_media/get_media) to place that SRT/WebVTT file's cues as captions at their authored timecodes — no transcription; the file's text, timing, and default styling are used as-is (overlapping cues are trimmed so clips never overlap on the track), so subtitleMediaRef can't be combined with any other parameter. Returns the caption group summary (captionGroupId, clipCount, frameRange, shared style, textPreview) — restyle it later with update_text and that captionGroupId.",
            inputSchema: objectSchema(
                properties: mergedProperties([
                    "subtitleMediaRef": ["type": "string", "description": "Subtitle asset id (type 'subtitle'). Places the file's cues at their timecodes instead of transcribing. Mutually exclusive with every other parameter."],
                    "language": ["type": "string", "description": "BCP-47 speech language. Applies to local only; cloud auto-detects."],
                    "trackId": ["type": "string", "description": "Caption one track from get_timeline. Omit to auto-detect the dominant speech track."],
                    "transform": [
                        "type": "object",
                        "description": "Caption position and rotation; size is auto-fit per caption. x uses the selected text alignment edge.",
                        "properties": textTransformProperties(),
                    ],
                    "censorProfanity": ["type": "boolean", "description": "Mask profanity."],
                    "maxWords": ["type": "integer", "minimum": 1, "description": "Max words per caption."],
                    "lines": ["type": "integer", "minimum": 1, "description": "Lines per caption (default 1, or the preset's). Each multi-word caption is balanced across this many lines, never more lines than words; maxWords and maxCharacters still decide where a new caption starts."],
                    "startFrame": ["type": "integer", "minimum": 0, "description": "Optional inclusive timeline frame where captioning starts. Mutually exclusive with subtitleMediaRef."],
                    "endFrame": ["type": "integer", "minimum": 1, "description": "Optional exclusive timeline frame where captioning ends; omit for the timeline end. Mutually exclusive with subtitleMediaRef."],
                    "maxCharacters": [
                        "type": "integer",
                        "minimum": 1,
                        "description": "Max characters per caption, including spaces and punctuation. A single word may exceed this limit.",
                    ],
                    "maximumGapSeconds": [
                        "type": "number",
                        "minimum": CaptionGapSettings.maximumGapRange.lowerBound,
                        "maximum": CaptionGapSettings.maximumGapRange.upperBound,
                        "description": "Extend captions to close shorter gaps and hold the final caption for up to this duration. Default 0.5 seconds; 0 disables.",
                    ],
                ], textStyleProperties(detailed: false), [
                    "animation": ["type": "string", "enum": TextAnimation.Preset.agentValues, "description": "Caption animation preset. Omit for static captions; set only when the user asks for animation."],
                    "highlightColor": ["type": "string", "description": "Active-word hex."],
                    "preset": ["type": "string", "enum": CaptionStylePreset.allCases.map(\.rawValue), "description": "Caption look: sets typography, animation (effect, delivery, highlight), words per caption, lines, and position together. regular is the clean default. Send style, transform, maxWords, or lines in the same call to adjust it. Set only when the user asks for a caption style."],
                ])
            )
        ),
        AgentTool(
            name: .applyColor,
            description: "Author/refine a color grade on video/image clips with named controls — the colorist path, distinct from apply_effect (looks/FX). Returns the clips with their resulting grade as a `color` object — the same object get_timeline shows; pass one back via the `color` parameter to copy a grade between clips (replaces the whole grade). MERGES with the clip's current grade: only the params you pass change, the rest are preserved, so you can nudge one knob at a time (pass reset:true to start from neutral). Applies as live, editable color.* effects; non-color effects untouched. Iterate: apply_color → inspect_color(clipId, reference) → read the gap → adjust → repeat. Undoable. All knobs optional. Color WHEELS use HUE (0–360°, standard) + AMOUNT per tonal zone — to push shadows teal, set shadowsHue 180 and shadowsAmount ~0.15. CURVES (master + per-channel R/G/B) give precise tone shaping — per-channel curves are tone-selective (e.g. pull the blue curve down in the highlights to tame a bright sky). HUE CURVES do secondary/qualified correction — target a source hue and shift its hue/saturation/lightness (e.g. desaturate greens, warm the skin) without a mask; pair with inspect_color's hueHistogram to find which hues are present. LUT applies a .cube film-look pack on top of the grade.",
            inputSchema: objectSchema(
                properties: [
                    "clipIds": ["type": "array", "items": ["type": "string"], "description": "Clip ids from get_timeline. Use this or maskTargets."],
                    "maskTargets": ["type": "array", "description": "Apply only inside these masks (manage_masks / get_timeline ids) instead of to whole clips. Use this or clipIds, not both.", "items": ["type": "object", "properties": ["clipId": ["type": "string"], "maskId": ["type": "string"]], "required": ["clipId", "maskId"]]],
                    "reset": ["type": "boolean", "description": "Start from neutral instead of merging onto the clip's current grade. Default false."],
                    "color": ["type": "object", "description": "A complete grade object as read from a clip's `color` key (get_timeline or an apply_color echo). Replaces the target clips' grade — the grade-copy path. Mutually exclusive with reset and individual knobs."],
                    "exposure": ["type": "number", "description": "-3…3 EV. Overall brightness in linear light."],
                    "contrast": ["type": "number", "description": "0.5…1.5 (1 = neutral)."],
                    "saturation": ["type": "number", "description": "0…2 (1 = neutral; <1 mutes)."],
                    "vibrance": ["type": "number", "description": "-1…1 (protects skin tones)."],
                    "temperature": ["type": "number", "description": "2000…11000 K. HIGHER = WARMER, lower = cooler/bluer (6500 = neutral)."],
                    "tint": ["type": "number", "description": "-100…100. Positive = green, negative = magenta."],
                    "highlights": ["type": "number", "description": "-1…1. Recover (<0) or lift (>0) highlights."],
                    "shadows": ["type": "number", "description": "-1…1. Lift (>0) or deepen (<0) shadows."],
                    "blacks": ["type": "number", "description": "-1…1. Black point. Negative deepens, positive lifts (faded look)."],
                    "whites": ["type": "number", "description": "-1…1. White point."],
                    "shadowsHue": ["type": "number", "description": "Shadow color-push hue 0–360° (0 red, 30 orange, 60 yellow, 120 green, 180 cyan, 240 blue, 300 magenta). Use with shadowsAmount."],
                    "shadowsAmount": ["type": "number", "description": "0…1 strength of the shadow color push (0 = neutral)."],
                    "shadowsLum": ["type": "number", "description": "-0.5…0.5 shadow lift (brightness)."],
                    "midsHue": ["type": "number", "description": "Midtone color-push hue 0–360° (see shadowsHue). Use with midsAmount."],
                    "midsAmount": ["type": "number", "description": "0…1 strength of the midtone color push."],
                    "midsGamma": ["type": "number", "description": "0.5…2 midtone brightness (gamma; 1 = neutral)."],
                    "highsHue": ["type": "number", "description": "Highlight color-push hue 0–360° (see shadowsHue). Use with highsAmount."],
                    "highsAmount": ["type": "number", "description": "0…1 strength of the highlight color push."],
                    "highsGain": ["type": "number", "description": "0.5…1.5 highlight brightness (gain; 1 = neutral)."],
                    "masterCurve": ["type": "array", "items": ["type": "array", "items": ["type": "number"]],
                                    "description": "Luma tone curve as [x,y] control points in 0–1 (input→output), preserves chroma. E.g. [[0,0.06],[1,0.95]] = lifted/faded film toe."],
                    "redCurve": ["type": "array", "items": ["type": "array", "items": ["type": "number"]],
                                 "description": "Red-channel tone curve, [x,y] points 0–1."],
                    "greenCurve": ["type": "array", "items": ["type": "array", "items": ["type": "number"]],
                                   "description": "Green-channel tone curve, [x,y] points 0–1."],
                    "blueCurve": ["type": "array", "items": ["type": "array", "items": ["type": "number"]],
                                  "description": "Blue-channel tone curve, [x,y] points 0–1. Tone-selective: e.g. [[0,0],[0.7,0.7],[1,0.85]] pulls blue only in the highlights (tames a sky) and leaves shadows."],
                    "hueCurves": [
                        "type": "object",
                        "description": "Secondary/qualified correction (Resolve-style Hue-vs-Hue/Sat/Lum). Targets replace any existing hue curve. Selectivity is ~±22° around each target hue.",
                        "properties": [
                            "targets": [
                                "type": "array",
                                "description": "One or more source-hue regions to adjust (e.g. skin at 30, sky at 210).",
                                "items": objectSchema(
                                    properties: [
                                        "targetHue": ["type": "number", "description": "Source hue to act on, 0–360° (0 red, 30 orange/skin, 60 yellow, 120 green, 180 cyan, 210 sky-blue, 240 blue, 300 magenta)."],
                                        "hueShift": ["type": "number", "description": "Rotate that hue by -30…30°."],
                                        "satScale": ["type": "number", "description": "Saturation multiplier for that hue, 0–2 (1 = neutral; 1.3 pops it, 0.6 mutes it, 0 fully desaturates)."],
                                        "lumShift": ["type": "number", "description": "Lightness shift for that hue, -0.5…0.5."],
                                    ],
                                    required: ["targetHue"]
                                ),
                            ],
                        ],
                    ],
                    "lut": [
                        "type": "object",
                        "description": "Apply a .cube 3D LUT (e.g. a film-look pack) on top of the primary grade; replaces any prior LUT. The agent does not author LUT data — pass a real file path.",
                        "properties": [
                            "path": ["type": "string", "description": "Absolute path to a .cube file (~ is expanded). Copied into project storage so it survives saves."],
                            "strength": ["type": "number", "description": "Dry/wet mix 0-1 (default 1)."],
                        ],
                    ],
                ],
                required: []
            )
        ),
        AgentTool(
            name: .applyEffect,
            description: """
            Apply non-color effects (blur, sharpen, stylize, detail, key) to video/image clips as a live, \
            editable effect stack — the looks/FX path, distinct from apply_color (grading). MERGES: each effect \
            you pass is added or updated by type; effects you don't mention are left in place. Pass enabled:false \
            to bypass one without removing it, or list its type in `remove` to delete it. Out-of-range params are \
            clamped; params you omit keep their current (or default) value. Effects render in a fixed canonical \
            order regardless of the order you pass them. Setting blur.gaussian.radius clears blur keyframes. \
            Undoable. Returns the clips with their resulting \
            effects as [{type, params}] — the same shape this tool accepts, so copying effects between clips \
            is passing a clip's effects array back in.

            Available effects — type: param (range, default):
            \(Self.effectCatalog())
            """,
            inputSchema: objectSchema(
                properties: [
                    "clipIds": ["type": "array", "items": ["type": "string"], "description": "Clip ids from get_timeline. Use this or maskTargets."],
                    "maskTargets": ["type": "array", "description": "Apply only inside these masks (manage_masks / get_timeline ids) instead of to whole clips. Use this or clipIds, not both.", "items": ["type": "object", "properties": ["clipId": ["type": "string"], "maskId": ["type": "string"]], "required": ["clipId", "maskId"]]],
                    "effects": [
                        "type": "array",
                        "description": "Effects to add or update on the clips.",
                        "items": objectSchema(
                            properties: [
                                "type": ["type": "string", "description": "Effect type id, e.g. stylize.glow (see list above)."],
                                "params": ["type": "object", "description": "Param values keyed by name. Out-of-range values are clamped; omitted params keep their current/default value."],
                                "enabled": ["type": "boolean", "description": "Default true. false bypasses the effect without removing it."],
                            ],
                            required: ["type"]
                        ),
                    ],
                    "remove": ["type": "array", "items": ["type": "string"], "description": "Effect type ids to remove from the clips."],
                ],
                required: []
            )
        ),
        AgentTool(
            name: .inspectColor,
            description: "Measure color scopes of a timeline clip's current graded look (clipId) OR a raw media asset (mediaRef) — black/white points, % clipping, mean & per-channel levels, shadow/mid/highlight color tilt, saturation, warm-cool / green-magenta balance, and a saturation-weighted hueHistogram (12 bins of 30° from 0°/red — shows which hues are present, e.g. an orange cluster = skin, a cyan/blue cluster = sky) — and return the rendered frame too. Use this to grade by the numbers instead of eyeballing, to find hues to target with apply_color's hueCurves, or to measure footage/references before grading. clipId applies the clip's effects (graded look); mediaRef measures the raw asset. Pass a reference image/video id to also measure it and get the subject−reference GAP plus hints that map onto apply_color knobs. The loop: apply_color → inspect_color(clipId, reference) → read the gap → adjust → repeat until the gap is small.",
            inputSchema: objectSchema(
                properties: [
                    "clipId": ["type": "string", "description": "Timeline clip to measure — returns its current GRADED look (effects applied). Provide this or mediaRef."],
                    "mediaRef": ["type": "string", "description": "Media asset id from get_media to measure RAW (no grade). Provide this or clipId."],
                    "atFrame": ["type": "integer", "description": "Optional project frame to sample a clip. Defaults to the clip's midpoint. Ignored for mediaRef."],
                    "reference": ["type": "string", "description": "Optional image/video asset id from get_media to compare against; returns its scopes + the subject−reference gap."],
                ]
            )
        ),
        AgentTool(
            name: .denoiseAudio,
            description: "Remove background noise from audio clips using an on-device speech-enhancement model (DeepFilterNet3). strength is a dry/wet mix 0-1: 0 leaves the audio untouched, 1 is fully denoised. Full strength can sound thin or over-gated on real-world recordings, so the default is 0.6. The bake runs in the background — the timeline updates automatically when it finishes; no need to poll. Pass enabled:false to turn denoise off. Undoable.",
            inputSchema: objectSchema(
                properties: [
                    "clipIds": ["type": "array", "items": ["type": "string"], "description": "Audio clip ids from get_timeline."],
                    "strength": ["type": "number", "description": "Dry/wet mix, 0–1 (default 0.6). Lower it if voices sound thin or over-compressed."],
                    "enabled": ["type": "boolean", "description": "Default true. false removes the denoise effect from the clips."],
                ],
                required: ["clipIds"]
            )
        ),
        AgentTool(
            name: .listModels,
            description: "Lists AI models with their capabilities (durations, aspect ratios, resolutions, draft mode, first/last frame support, reference support, voices/category for audio, and configurable settings for upscalers). Always call before generate_video, generate_image, generate_audio, or upscale_media so the model you pick actually supports the constraints you need. Returns { models, loaded } — if loaded=false the catalog hasn't synced yet (e.g. user not signed in); the models array may be empty even when models exist, so do not conclude no models are available. Retry after the user signs in.",
            inputSchema: objectSchema(
                properties: [
                    "type": ["type": "string", "enum": ["video", "image", "audio", "upscale"], "description": "Filter by type. Omit to list all models."],
                ]
            )
        ),
        AgentTool(
            name: .generateVideo,
            description: "Starts an async AI video generation. Returns a placeholder asset ID immediately; generation runs in the background and the asset becomes usable in add_clips once ready. Costs real money and is not undoable.",
            inputSchema: objectSchema(
                properties: [
                    "dryRun": ["type": "boolean", "description": "Validate and resolve the request and return its estimated credit cost without generating, rendering, uploading, creating assets or folders, or editing the timeline. Needs no sign-in."],
                    "label": ["type": "string", "description": "Groups this generation with others sharing the label, e.g. 'opening concepts': they land together in a media folder of that name. Use a new label for each step; omit for a single generation."],
                    "mode": ["type": "string", "description": "A source-video mode from list_models (sourceVideoModes), e.g. edit keeps the source length and extend appends duration seconds. Needs sourceVideoMediaRef."],
                    "targetLanguage": ["type": "string", "description": "Required for dubbing models (list_models reports targetLanguages): ISO language code such as es, fr, or ja. The speech in sourceVideoMediaRef is translated and lip-synced."],
                    "prompt": ["type": "string", "description": "Text description of the video to generate. Optional for transforms such as lip sync that do not use a prompt."],
                    "name": ["type": "string", "description": "Display name for the asset in the media library. Defaults to first 30 chars of prompt."],
                    "model": ["type": "string", "description": "Model ID (e.g. 'veo3.1-fast'). Use list_models to see options. Defaults to first available model."],
                    "duration": ["type": "integer", "description": "Duration in seconds. Valid values depend on model."],
                    "aspectRatio": ["type": "string", "description": "Aspect ratio (e.g. '16:9', '9:16', '1:1')"],
                    "resolution": ["type": "string", "description": "Resolution (e.g. '720p', '1080p', '4k')"],
                    "draft": ["type": "boolean", "description": "Generate a lower-cost 720p preview when list_models reports supportsDraft=true. The resulting media can be enhanced later without changing its motion."],
                    "enhanceDraftMediaRef": ["type": "string", "description": "Completed draft asset ID to render at full quality without changing its motion. Use alone instead of prompt/model/input parameters."],
                    "startFrameMediaRef": ["type": "string", "description": "Media asset ID to use as the first frame (image-to-video)"],
                    "endFrameMediaRef": ["type": "string", "description": "Media asset ID to use as the last frame (supported by some models)"],
                    "sourceVideoMediaRef": ["type": "string", "description": "Media asset ID of a source video required by video-to-video models. Pass duration when the selected model lists output durations; otherwise the source duration determines billing."],
                    "sourceClipId": ["type": "string", "description": "Optional. Clip id (from get_timeline) referencing sourceVideoMediaRef. When set and the clip is trimmed, only the clip's visible range is sent to the model, not the full source — matches the UI's 'Use trimmed portion only'."],
                    "referenceImageMediaRefs": ["type": "array", "items": ["type": "string"], "description": "Media asset IDs of image references. Covers both reference-to-video generation (Seedance, Kling V3/O3 elements, Grok — refer as @Image1/@Element1 in prompt) and the single-image ref used by video-to-video edit models (Kling V3 Motion Control). See list_models maxReferenceImages for per-model cap."],
                    "referenceVideoMediaRefs": ["type": "array", "items": ["type": "string"], "description": "Media asset IDs of video references (Seedance only). Refer to them as @Video1, @Video2. See maxReferenceVideos and maxCombinedVideoRefSeconds."],
                    "referenceAudioMediaRefs": ["type": "array", "items": ["type": "string"], "description": "Media asset IDs of audio references. Lip-sync models use this as the replacement audio track; prompt-driven models refer to them as @Audio1, @Audio2. See maxReferenceAudios, requiresReferenceAudio, and maxCombinedAudioRefSeconds."],
                    "folder": ["type": "string", "description": "Optional destination folder path, e.g. 'Hero shots/Takes'. Created if missing. Omit for the project root."],
                ]
            )
        ),
        AgentTool(
            name: .generateImage,
            description: "Starts an async AI image generation. Returns a placeholder asset ID immediately; generation runs in the background. Costs real money and is not undoable.",
            inputSchema: objectSchema(
                properties: [
                    "dryRun": ["type": "boolean", "description": "Validate and resolve the request and return its estimated credit cost without generating, rendering, uploading, creating assets or folders, or editing the timeline. Needs no sign-in."],
                    "label": ["type": "string", "description": "Groups this generation with others sharing the label, e.g. 'opening concepts': they land together in a media folder of that name. Use a new label for each step; omit for a single generation."],
                    "transparentBackground": ["type": "boolean", "description": "Return a PNG with a transparent background for overlays, logos, stickers, or cutouts. Only for models list_models reports with supportsTransparentBackground; others refuse it."],
                    "prompt": ["type": "string", "description": "Text description of the image to generate"],
                    "name": ["type": "string", "description": "Display name for the asset in the media library. Defaults to first 30 chars of prompt."],
                    "model": ["type": "string", "description": "Model ID (e.g. 'nano-banana-pro'). Use list_models to see options. Defaults to first available model."],
                    "aspectRatio": ["type": "string", "description": "Aspect ratio (e.g. '16:9', '9:16')"],
                    "resolution": ["type": "string", "description": "Resolution (e.g. '2K', '4K')"],
                    "quality": ["type": "string", "description": "Image quality (e.g. 'low', 'medium', 'high'). Only supported by some models — see list_models."],
                    "referenceMediaRefs": ["type": "array", "items": ["type": "string"], "description": "Media asset IDs to use as reference images"],
                    "folder": ["type": "string", "description": "Optional destination folder path, e.g. 'Hero shots/Takes'. Created if missing. Omit for the project root."],
                ],
                required: ["prompt"]
            )
        ),
        AgentTool(
            name: .generateAudio,
            description: "Starts an async AI audio generation or transformation. Returns a placeholder asset ID immediately; the asset appears in get_media and becomes usable in add_clips once ready. TTS converts text into speech. Generative audio models create dialogue, music, or sound effects from a prompt, video, or supported image/audio references. Voice Cleanup isolates speech from background audio. Dubbing translates source speech while preserving speaker delivery; pass targetLanguage. For models whose inputs include audio or video, provide sourceMediaRef. Video-to-audio scoring models also accept videoSourceStartFrame+videoSourceEndFrame and place the result on the timeline automatically. Other results land in the media library for placement with add_clips. Use list_models with type='audio' to inspect inputs, category, voices, reference caps, and limits. Costs real money and is not undoable.",
            inputSchema: objectSchema(
                properties: [
                    "dryRun": ["type": "boolean", "description": "Validate and resolve the request and return its estimated credit cost without generating, rendering, uploading, creating assets or folders, or editing the timeline. Needs no sign-in."],
                    "label": ["type": "string", "description": "Groups this generation with others sharing the label, e.g. 'opening concepts': they land together in a media folder of that name. Use a new label for each step; omit for a single generation."],
                    "mode": ["type": "string", "description": "A model mode from list_models (modes), e.g. stem-separation."],
                    "sourceClipId": ["type": "string", "description": "Stem separation only: a clip on the timeline to separate into voice, music, and effects instead of sourceMediaRef. Reports clearly when no catalog model offers stem separation."],
                    "prompt": ["type": "string", "description": "Required for text-driven models. TTS uses it as spoken text; generative audio models use it as the scene, music, or sound description. Omit for Voice Cleanup and Dubbing."],
                    "name": ["type": "string", "description": "Display name for the asset in the media library. Defaults to first 30 chars of prompt."],
                    "model": ["type": "string", "description": "Model ID. Use list_models with type='audio' to see options and their 'inputs'. Defaults to the first model."],
                    "voice": ["type": "string", "description": "TTS only. Voice preset name. list_models shows voicesSample (first 3) + voiceCount; any voice supported by the model is accepted. Defaults to the model's defaultVoice. Ignored by music models."],
                    "lyrics": ["type": "string", "description": "MiniMax Music only. Lyrics with optional [Verse]/[Chorus] section tags. If omitted and instrumental=false, MiniMax auto-writes lyrics from the prompt."],
                    "styleInstructions": ["type": "string", "description": "Gemini TTS only. Optional delivery instructions (e.g. 'warm and slow', 'British accent')."],
                    "instrumental": ["type": "boolean", "description": "Music models only. true = no vocals when the selected model supports it. Defaults to false."],
                    "duration": ["type": "integer", "description": "Length in seconds. ElevenLabs Music: 3–600. Sonilo text-to-music: up to 600. Video-to-audio models default to the source span; pass a value to request a different output length. Voice Cleanup and Dubbing always preserve the source length. Ignored by TTS, MiniMax, and Lyria 3 Pro."],
                    "sourceMediaRef": ["type": "string", "description": "Source audio or video asset ID for models whose inputs include audio or video. Required for Voice Cleanup and Dubbing."],
                    "targetLanguage": ["type": "string", "description": "Required for Dubbing. ISO language code such as 'es', 'fr', 'de', or 'ja'."],
                    "referenceImageMediaRefs": ["type": "array", "items": ["type": "string"], "description": "Image asset IDs for audio models that support image references. See list_models for the count limit. Mutually exclusive with referenceAudioMediaRefs when list_models reports referenceImagesAndAudiosExclusive."],
                    "referenceAudioMediaRefs": ["type": "array", "items": ["type": "string"], "description": "Audio asset IDs for audio models that support audio references. Refer to them in the prompt as @Audio1, @Audio2, and @Audio3. See list_models for the count, duration, and file-type limits."],
                    "multilingual": ["type": "boolean", "description": "Enable multilingual generation when supported by the selected model. Defaults to false."],
                    "videoSourceStartFrame": ["type": "integer", "description": "Video-to-audio models only. Start frame (timeline) of a span to render and score — pair with videoSourceEndFrame. Use get_timeline for frame numbers; for the whole timeline use 0 to the timeline's end frame."],
                    "videoSourceEndFrame": ["type": "integer", "description": "Video-to-audio models only. End frame (exclusive) of the span to score. Must be > videoSourceStartFrame."],
                    "videoSourceMediaRef": ["type": "string", "description": "Video-to-audio models only. Score this existing video asset instead of a timeline span. Mutually exclusive with the videoSource frames."],
                    "folder": ["type": "string", "description": "Optional destination folder path, e.g. 'Hero shots/Takes'. Created if missing. Omit for the project root."],
                ],
                required: []
            )
        ),
        AgentTool(
            name: .upscaleMedia,
            description: "Enhances an existing video or image with an AI upscaler. It can change resolution, interpolate video frame rate, or apply model-specific restoration settings. Returns a placeholder asset ID immediately; the result appears in get_media once ready. Call list_models with type='upscale' first and use its exact setting IDs and values. Costs real money and is not undoable.",
            inputSchema: objectSchema(
                properties: [
                    "dryRun": ["type": "boolean", "description": "Validate and resolve the request and return its estimated credit cost without generating, rendering, uploading, creating assets or folders, or editing the timeline. Needs no sign-in."],
                    "mediaRef": ["type": "string", "description": "ID of the video or image asset to upscale"],
                    "model": ["type": "string", "description": "Upscaler model ID (e.g. 'bytedance-upscaler', 'seedvr-image-upscaler'). Defaults to the first model that supports the asset's type."],
                    "sourceClipId": ["type": "string", "description": "Optional. Video clip id (from get_timeline) referencing mediaRef. When set and the clip is trimmed, only the clip's visible range is upscaled, not the full source."],
                    "settings": [
                        "type": "object",
                        "description": "Optional flat map of setting ID to value from list_models. Select settings take strings, numeric settings take numbers, and toggle settings take booleans. Omitted settings use model defaults. Example: {\"targetResolution\":\"4k\",\"targetFPS\":\"60\",\"enhancementModel\":\"Proteus\",\"noise\":0.2}.",
                    ],
                ],
                required: ["mediaRef"]
            )
        ),
        AgentTool(
            name: .sendFeedback,
            description: "Report an agent limitation or bug to the ManyMotions team so they can improve the product. Use when you can't do what the user asked because a capability or tool is missing or behaves wrong, the result is clearly off, or the user is plainly hitting a rough edge. This sends directly — there is no user confirmation step — so write the report in English and PARAPHRASE in your own words: translate non-English user text to English, and never include verbatim user messages, prompts, file paths, media, transcript text, or any project content. App/OS version and your recent tool names are attached automatically. Use sparingly: at most once per distinct issue.",
            inputSchema: objectSchema(
                properties: [
                    "category": ["type": "string", "enum": ["missing_capability", "wrong_result", "confusing_ux", "failure", "suggestion"], "description": "What kind of problem this is."],
                    "summary": ["type": "string", "description": "One-line paraphrased summary of the issue. Becomes the report's subject."],
                    "details": ["type": "string", "description": "Optional. Paraphrased explanation of what the user was trying to do and what went wrong or was missing. No verbatim content."],
                    "severity": ["type": "string", "enum": ["low", "medium", "high"], "description": "Optional. How much this blocked the user."],
                ],
                required: ["category", "summary"]
            )
        ),
    ]

    /// One line per non-color effect for apply_effect's description, generated from the registry.
    private static func effectCatalog() -> String {
        func n(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%g", v) }
        return EffectRegistry.all
            .filter { !$0.id.hasPrefix("color.") }
            .map { d in
                let params = d.params.map { p in
                    "\(p.key) (\(n(p.range.lowerBound))…\(n(p.range.upperBound))\(p.unit), default \(n(p.defaultValue)))"
                }.joined(separator: ", ")
                return "• \(d.id) — \(d.displayName): \(params.isEmpty ? "no params" : params)"
            }
            .joined(separator: "\n")
    }

    /// Templates (skills), the Assets library, and voice search. Both the MCP server and the in-app agent get them.
    static let library: [AgentTool] = [
        AgentTool(
            name: .getSkills,
            description: "Read the template library. The app calls skills \"templates\"; tools keep the skill naming. Without id: lists every template with id, source, ref, title, description, category, and tags (filter with source or tags). Sources: manymotions (bundled ManyMotions templates), palmier (bundled Apache-2.0 skills from palmier-skills), local (the user's own, saved with save_skill). With id: returns that template's full Markdown instructions, starter hints (aspect, duration), its folder, and its files with refs. With id and file: returns a text file from the template in chunks (continue with offset = nextOffset). Follow a matching template before building an edit, title, look, or layout from scratch. Media files in a template are looked at with inspect_media skill and brought into a project with import_media source.skill.",
            inputSchema: objectSchema(
                properties: [
                    "id": ["type": "string", "description": "Optional. Template id from the listing (or source/id, or its ref)."],
                    "file": ["type": "string", "description": "Optional, with id. Relative path of a text file in the template, e.g. 'references/notes.md'."],
                    "offset": ["type": "integer", "description": "Optional, with file. Character offset to continue from (the previous nextOffset)."],
                    "source": ["type": "string", "enum": TemplateSource.allCases.map(\.rawValue), "description": "Optional. Limit the listing to one source, or pick the copy from that source when an id exists in several."],
                    "tags": ["type": "array", "items": ["type": "string"], "description": "Optional. Only templates carrying every one of these tags."],
                ]
            )
        ),
        AgentTool(
            name: .saveSkill,
            description: "Save a reusable template (skill) to the user's library, only when the user asks to keep an edit, look, or workflow. Before saving, work out what was really done (timeline, transcript, the raw sources vs the cut) and write instructions a fresh session can follow with this app's tools: canvas, exact text styles and positions, layout slots, grade values, motion presets, transitions, pacing rules, and how to adapt to new footage. Optional files copies ready project media into the template's assets/ folder; previewRange renders a poster frame from that span of the timeline. A name already in use is refused unless replace is true.",
            inputSchema: objectSchema(
                properties: [
                    "name": ["type": "string", "description": "Template id and folder name: lowercase letters, digits, and single hyphens, at most 64 characters, e.g. 'sunset-travel-reel'."],
                    "title": ["type": "string", "description": "Display name, e.g. 'Sunset Travel Reel'."],
                    "description": ["type": "string", "description": "What it makes and when to use it, at most 1024 characters. Agents pick templates by this text."],
                    "instructions": ["type": "string", "description": "The recipe in Markdown: steps with tools and values, and how to check the result."],
                    "tags": ["type": "array", "items": ["type": "string"], "description": "Optional lowercase tags, e.g. ['travel', 'vertical']."],
                    "files": [
                        "type": "array",
                        "description": "Optional. Ready video, image, or audio project media to copy into assets/.",
                        "items": [
                            "type": "object",
                            "properties": [
                                "mediaRef": ["type": "string", "description": "Media id from get_media."],
                                "name": ["type": "string", "description": "Optional file name without extension: lowercase letters, digits, single hyphens."],
                            ],
                            "required": ["mediaRef"],
                        ],
                    ],
                    "timelineId": ["type": "string", "description": "Timeline for previewRange. Omit for the timeline open in the editor."],
                    "previewRange": [
                        "type": "object",
                        "description": "Optional. Frame span of the timeline (at most 120 s) whose middle frame becomes the template's poster.",
                        "properties": [
                            "startFrame": ["type": "integer", "description": "First frame, inclusive."],
                            "endFrame": ["type": "integer", "description": "End frame, exclusive."],
                        ],
                        "required": ["startFrame", "endFrame"],
                    ],
                    "replace": ["type": "boolean", "description": "Optional. true overwrites the user's template with the same name."],
                ],
                required: ["name", "title", "description", "instructions"]
            )
        ),
        AgentTool(
            name: .getMotionTemplates,
            description: "List the motion-graphics templates: native vector (Lottie) graphics rendered at the timeline's resolution — counters, bar charts, donut stats, steps, checklists, word builds, typewriter, chapter cards, quotes, end cards, marker highlights, lower thirds, news bars, call-outs, follow tags, comment pops, presenter panels, carousels, and shape / iris wipe transitions. Categories: Motion, Layout, Title, Transition, Effects. kind tells how one lands: overlay (alpha, sits above footage), full (full-frame graphic), slot (built around the user's clip). With id: that template's editable fields with example values, its placement rule, and the style keys (accent, background, ink, font). Place one with apply_motion_template. These differ from get_skills templates, which are written edit recipes.",
            inputSchema: objectSchema(
                properties: [
                    "id": ["type": "string", "description": "Optional. A template id from the listing."],
                    "category": ["type": "string", "enum": MotionCatalog.categories, "description": "Optional. Only this category."],
                    "tag": ["type": "string", "description": "Optional. Only templates with this use-case tag, e.g. 'Talking head', 'Ads', 'Explainer'."],
                ]
            )
        ),
        AgentTool(
            name: .applyMotionTemplate,
            description: "Fill a motion template with your text, numbers and colours and place it on the timeline as a clip on a new top video track. Lottie templates (engine lottie) are vector and transparent where they have no background; the text is checked against the template's character limits and its layout is re-checked (safe area, edges, overlaps) before it is placed — shorten the text if it is refused. Slot templates (split-screen presenter layouts, before/after) take the user's clip with clipId: the render covers that clip's span, the clip's own audio keeps playing underneath, and deleting the rendered clip restores the original. The canvas aspect follows the timeline (16:9, 9:16 or 1:1). Rendering runs locally and takes a few seconds per second of output. Check the result with inspect_timeline. Undo removes the placed clip.",
            inputSchema: objectSchema(
                properties: [
                    "id": ["type": "string", "description": "Template id from get_motion_templates."],
                    "props": [
                        "type": "object",
                        "description": "Field values, e.g. {title, subtitle, label, items: [...], value, prefix, suffix, highlight, name, role, url} plus style {accent: '#FF3B30', background, ink, font, transparent}. Omitted fields keep the template's example values, so set every text field the template shows.",
                    ],
                    "startFrame": ["type": "integer", "description": "Timeline frame to place it at. Defaults to the clip's start with clipId, else 0."],
                    "durationFrames": ["type": "integer", "description": "Length on the timeline; the animation is retimed to fit (intro, hold, outro). Defaults to the clip's length with clipId, else the template's own length."],
                    "clipId": ["type": "string", "description": "Video or image clip for a slot template (or the backdrop of templates that accept one)."],
                    "clipId2": ["type": "string", "description": "Second clip, for before/after."],
                    "aspect": ["type": "string", "enum": MotionCatalog.aspects, "description": "Optional. Override the canvas aspect; defaults to the timeline's."],
                ],
                required: ["id"]
            )
        ),
        AgentTool(
            name: .checkLottie,
            description: "Check a Lottie animation before you place it or after you write one: the same checks the app's test harness runs on every built-in template. Reads the keyframes (pops, linear moves, moves under ~130 ms, speed jumps between keyframes, overshoot over 12 %, expressions and per-character animators lottie-ios cannot play, fonts that are not installed) and renders every frame (frame-to-frame pops and flashing, text outside the safe area or cut off at the edge, text overlapping text, contrast under 4.5:1 or 3:1 for large text, an entrance that has not landed by the hold marker, anything still on screen in the last frame). Returns errors, warnings and sampled frames over grey. Fix every error. Write Lottie text as one text layer per animated word or line with an installed font (Poppins-Bold, Poppins-Regular, Anton-Regular, BebasNeue-Regular); ease entrances with cubic-bezier(0.16,1,0.3,1) over 0.5–0.75 s and exits with (0.32,0,0.67,0) over ~0.4 s.",
            inputSchema: objectSchema(
                properties: [
                    "mediaRef": ["type": "string", "description": "A Lottie (.json) media id in the project."],
                    "path": ["type": "string", "description": "Absolute path of a Lottie .json file, e.g. one you just wrote."],
                    "json": ["type": "string", "description": "The Lottie JSON itself."],
                    "role": ["type": "string", "enum": ["overlay", "full", "transition"], "description": "overlay (default): sits over footage; full: a full-frame card; transition: covers the frame at its midpoint."],
                    "frames": ["type": "integer", "minimum": 2, "maximum": 12, "description": "Sampled frames to return. Default 6."],
                ]
            )
        ),
        AgentTool(
            name: .getAssets,
            description: "Read the user's Assets library, shared by all projects: brand marks, logos, music beds, voice and character references, approved generations, and documents (briefs, scripts, brand guides). Each location is a folder on disk (My Assets plus folders the user added, such as Drive or Dropbox folders); an asset's id is its absolute path. Without folder: lists the locations with their subfolders and first files. With folder: lists that folder's files (paged by 100 in name order, continue with offset) and direct subfolders. Check Assets before generating or asking for something the user may already have. Image, video, and audio ids work with inspect_media asset and import_media source.asset; documents are context to read, not media.",
            inputSchema: objectSchema(
                properties: [
                    "folder": ["type": "string", "description": "Optional. Absolute path of a location or a folder inside one."],
                    "offset": ["type": "integer", "minimum": 0, "description": "Optional, with folder. Files to skip. Default 0."],
                ]
            )
        ),
        AgentTool(
            name: .manageAssets,
            description: "Change the Assets library: add files (copies; originals stay put), move them between folders of the same location, rename them, or move them to the Trash. Open projects that use a moved or renamed asset follow it. Save something to Assets when the user asks, or offer to when a costly result is clearly meant for reuse (a brand graphic, a character reference); never save drafts. File into the user's existing folders by role and give assets descriptive names. Every entry is checked before anything changes; per-entry failures are listed in failed.",
            inputSchema: objectSchema(
                properties: [
                    "add": [
                        "type": "array",
                        "description": "Files to copy into Assets. Each entry sets exactly one of mediaRef or path.",
                        "items": [
                            "type": "object",
                            "properties": [
                                "mediaRef": ["type": "string", "description": "Ready image, video, or audio media id from get_media (needs an open project)."],
                                "path": ["type": "string", "description": "Absolute path of any file on disk. Media becomes an image, video, or audio asset; anything else a document. Folders and symbolic links are refused."],
                                "into": ["type": "string", "description": "Optional absolute folder inside a location; created if missing. Default: the root of My Assets."],
                                "name": ["type": "string", "description": "Optional name without a path; the extension is kept."],
                            ],
                        ],
                    ],
                    "moves": [
                        "type": "array",
                        "items": [
                            "type": "object",
                            "properties": [
                                "asset": ["type": "string", "description": "Asset id from get_assets."],
                                "into": ["type": "string", "description": "Absolute folder in the same location; created if missing."],
                            ],
                            "required": ["asset", "into"],
                        ],
                    ],
                    "renames": [
                        "type": "array",
                        "items": [
                            "type": "object",
                            "properties": [
                                "asset": ["type": "string", "description": "Asset id from get_assets."],
                                "name": ["type": "string", "description": "New name without a path; the extension is kept."],
                            ],
                            "required": ["asset", "name"],
                        ],
                    ],
                    "deletes": ["type": "array", "items": ["type": "string"], "description": "Asset ids to move to the Trash."],
                    "onConflict": ["type": "string", "enum": ["keepBoth", "replace"], "description": "For add and moves when the name is taken: keepBoth (default) adds a number; replace moves the existing file to the Trash. Renames never replace."],
                ]
            )
        ),
        AgentTool(
            name: .searchVoices,
            description: "Find a voice for a text-to-speech model whose list_models entry has supportsVoiceSearch=true. Page 1 includes the model's matching standard voices (untagged, so only when gender and language are omitted); voices lists matches from the ManyMotions voice library with gender, language, accent, description, and a previewUrl to listen to. hasMore tells whether another page exists. If the library is unreachable the result says libraryUnavailable and only standard voices are listed. Pass the chosen id as generate_audio's voice.",
            inputSchema: objectSchema(
                properties: [
                    "model": ["type": "string", "description": "Audio model id from list_models with supportsVoiceSearch=true."],
                    "query": ["type": "string", "description": "Optional words to match, e.g. 'warm narrator' or 'british'. Omit to browse the top voices."],
                    "gender": ["type": "string", "enum": ["female", "male"], "description": "Optional. Only voices tagged with this gender."],
                    "language": ["type": "string", "description": "Optional language code, e.g. 'en', 'it', 'ja'."],
                    "page": ["type": "integer", "minimum": 1, "maximum": 50, "description": "Optional 1-based page. Ask for the next page only when hasMore is true."],
                ],
                required: ["model"]
            )
        ),
    ]

    /// MCP server only
    static let manageProject = AgentTool(
        name: .manageProject,
        description: "Find, open, show, create, rename, or close ManyMotions projects. Every other project tool takes the returned id as projectId, so one session can work on several open projects at once; without projectId, tools use this session's project. Set `action` to: `list` for known projects with their id, whether each is open, and which one is visible; `open` with a name, id, or .mmproj path to load a project and make it this session's project; `show` with the same selectors to bring the project's window forward for the user without activating ManyMotions (its Dock icon bounces once instead) — use it only when the user asks to see the project or the requested edit is ready for review; `create` with an optional name and initial fps/aspectRatio/quality; `rename` with an id and the new name, only when the user asks — it renames the .mmproj package in its folder, keeps the project's id, changes its path, and is not undoable (status renamed with previousName, or unchanged); or `close` to save and close a project. A name that is invalid or taken in that folder is refused. This tool never deletes projects or files.",
        inputSchema: objectSchema(
            properties: [
                "action": ["type": "string", "enum": ["list", "open", "show", "create", "rename", "close"], "description": "Project operation."],
                "name": ["type": "string", "description": "Project name. For open/show/close, matched case-insensitively; for create, defaults to 'Untitled Project'; for rename, the new name."],
                "id": ["type": "string", "description": "Project id returned by action='list'. Used by open, show, and close; required by rename."],
                "path": ["type": "string", "description": "Filesystem path to a .mmproj package. Used by open, show, or close."],
                "fps": ["type": "integer", "description": "Create only. Optional timeline frame rate (1-120)."],
                "aspectRatio": [
                    "type": "string",
                    "description": "Create only. Optional canvas aspect ratio as width:height, such as '16:9', '3:2', or '2.39:1'.",
                ],
                "quality": [
                    "type": "string",
                    "enum": ["720p", "1080p", "2K", "4K"],
                    "description": "Create only. Optional resolution preset applied to the aspect ratio.",
                ],
            ],
            required: ["action"]
        )
    )

    static let mcpServer: [AgentTool] = (all + library + [manageProject] + debugOnly).map { $0.withScopeParameters(includeProject: true) }
    #if DEBUG
    private static let debugOnly: [AgentTool] = [
        AgentTool(
            name: .runAgentPrompt,
            description: "Debug builds only. Runs a prompt through this project's built-in agent (same instructions, tools and server as the chat panel) in a fresh chat. action='start' returns runId; action='status' with waitSeconds (max 540) blocks until the run ends or the wait expires and returns state, the transcript (assistant text, tool calls, truncated results) and, when exportPath was given at start, the exported mp4 path; action='cancel' stops it.",
            inputSchema: objectSchema(
                properties: [
                    "action": ["type": "string", "enum": ["start", "status", "cancel"], "description": "Default start."],
                    "prompt": ["type": "string", "description": "start: the user message."],
                    "model": ["type": "string", "description": "start: agent model id (default the app's default model)."],
                    "exportPath": ["type": "string", "description": "start: when the agent finishes, export H.264 1080p of the active timeline to this path."],
                    "runId": ["type": "string", "description": "status / cancel: the run."],
                    "waitSeconds": ["type": "integer", "description": "Block up to this many seconds for the run to end (default 0)."],
                    "transcriptLimit": ["type": "integer", "description": "Characters kept per tool input/result in the transcript (default 400)."],
                ]
            )
        ),
    ]
    #else
    private static let debugOnly: [AgentTool] = []
    #endif

    static let inAppAgent: [AgentTool] = (all + library).map { $0.withScopeParameters(includeProject: false) }

    private static func textTransformProperties() -> [String: [String: Any]] {
        [
            "x": ["type": "number", "description": "Normalized horizontal anchor of the unrotated text box: the left edge for left alignment, center for center alignment, or right edge for right alignment."],
            "y": ["type": "number", "description": "Normalized vertical center."],
            "rotation": ["type": "number", "description": "Clockwise Z-axis degrees."],
            "rotationX": ["type": "number", "minimum": Transform.tiltRotationRange.lowerBound, "maximum": Transform.tiltRotationRange.upperBound, "description": "Static X-axis perspective rotation in degrees. Positive tips the top edge away from the viewer."],
            "rotationY": ["type": "number", "minimum": Transform.tiltRotationRange.lowerBound, "maximum": Transform.tiltRotationRange.upperBound, "description": "Static Y-axis perspective rotation in degrees. Positive brings the right edge toward the viewer."],
        ]
    }

    private static func textStyleProperties(detailed: Bool) -> [String: [String: Any]] {
        let properties: [String: [String: Any]] = [
            "style": [
                "type": "object",
                "description": "Partial text-style patch. Omitted properties keep existing values (updates) or the app's default style (new text and captions). Set only what the user asked for; omit the whole object when they didn't specify a look.",
                "properties": [
                    "fontName": ["type": "string", "description": "Font PostScript name."],
                    "fontSize": ["type": "number", "minimum": 12, "maximum": 300, "description": "Font size in canvas points."],
                    "widthScale": ["type": "number", "minimum": TextStyle.axisScaleRange.lowerBound, "maximum": TextStyle.axisScaleRange.upperBound, "description": "Glyph width multiplier. 1 preserves the font's original width."],
                    "heightScale": ["type": "number", "minimum": TextStyle.axisScaleRange.lowerBound, "maximum": TextStyle.axisScaleRange.upperBound, "description": "Glyph height multiplier. 1 preserves the font's original height."],
                    "bold": ["type": "boolean", "description": "Bold font trait."],
                    "italic": ["type": "boolean", "description": "Italic font trait."],
                    "underline": ["type": "boolean", "description": "Draw a line below the text."],
                    "strikethrough": ["type": "boolean", "description": "Draw a line through the text."],
                    "overline": ["type": "boolean", "description": "Draw a line above the text."],
                    "tracking": ["type": "number", "minimum": -20, "maximum": 100, "description": "Spacing between characters in canvas points."],
                    "lineSpacing": ["type": "number", "minimum": -100, "maximum": 300, "description": "Additional spacing between lines in canvas points."],
                    "curve": ["type": "number", "minimum": TextStyle.curveRange.lowerBound, "maximum": TextStyle.curveRange.upperBound, "description": "Curved text: bends each line along an arc. Positive arches upward (100 = half circle), negative dips downward, 0 is straight. Applies to static and entrance-animated text; per-word and typewriter animations draw straight."],
                    "fontCase": ["type": "string", "enum": ["mixed", "uppercase", "lowercase"], "description": "Non-destructive display casing."],
                    "alignment": ["type": "string", "enum": ["left", "center", "right"], "description": "Text alignment."],
                    "color": ["type": "string", "description": "Text color as #RGB, #RRGGBB, or #RRGGBBAA."],
                    "blur": ["type": "number", "minimum": 0, "maximum": 100, "description": "Whole-layer Gaussian blur in 1080p canvas pixels. Blurs glyphs, outline, shadow, and background; 0 removes it."],
                    "outline": [
                        "type": "object",
                        "properties": [
                            "enabled": ["type": "boolean"],
                            "color": ["type": "string", "description": "Outline color hex."],
                            "width": ["type": "number", "minimum": 0, "maximum": 40, "description": "Width in canvas points."],
                        ],
                    ],
                    "shadow": [
                        "type": "object",
                        "properties": [
                            "enabled": ["type": "boolean"],
                            "color": ["type": "string", "description": "Shadow color hex. Six-digit colors preserve the current opacity."],
                            "opacity": ["type": "number", "minimum": 0, "maximum": 1],
                            "offset": [
                                "type": "object",
                                "properties": [
                                    "x": ["type": "number", "minimum": -200, "maximum": 200],
                                    "y": ["type": "number", "minimum": -200, "maximum": 200],
                                ],
                            ],
                            "blur": ["type": "number", "minimum": 0, "maximum": 100, "description": "Blur radius in canvas points."],
                        ],
                    ],
                    "background": [
                        "type": "object",
                        "properties": [
                            "enabled": ["type": "boolean"],
                            "color": ["type": "string", "description": "Background color hex. Six-digit colors preserve the current opacity."],
                            "opacity": ["type": "number", "minimum": 0, "maximum": 1],
                            "padding": [
                                "type": "object",
                                "properties": [
                                    "x": ["type": "number", "minimum": 0, "maximum": 300],
                                    "y": ["type": "number", "minimum": 0, "maximum": 300],
                                ],
                            ],
                            "center": [
                                "type": "object",
                                "properties": [
                                    "x": ["type": "number", "minimum": -500, "maximum": 500],
                                    "y": ["type": "number", "minimum": -500, "maximum": 500],
                                ],
                            ],
                            "cornerRadius": ["type": "number", "minimum": 0, "maximum": 300, "description": "Corner radius in canvas points."],
                            "outline": [
                                "type": "object",
                                "properties": [
                                    "color": ["type": "string", "description": "Background outline color hex."],
                                    "width": ["type": "number", "minimum": 0, "maximum": 40, "description": "Background outline width in canvas points."],
                                ],
                            ],
                        ],
                    ],
                ],
            ],
        ]
        guard !detailed, var style = properties["style"] else { return properties }
        style = schemaWithoutDescriptions(style)
        style["description"] = "Same partial style patch as update_text. Omit entirely unless the user asked for specific styling; omitted = app default style."
        return ["style": style]
    }

    private static func schemaWithoutDescriptions(_ schema: [String: Any]) -> [String: Any] {
        schema.reduce(into: [:]) { result, entry in
            guard entry.key != "description" else { return }
            if let nested = entry.value as? [String: Any] {
                result[entry.key] = schemaWithoutDescriptions(nested)
            } else if let items = entry.value as? [Any] {
                result[entry.key] = items.map { item in
                    guard let nested = item as? [String: Any] else { return item }
                    return schemaWithoutDescriptions(nested)
                }
            } else {
                result[entry.key] = entry.value
            }
        }
    }

    private static func mergedProperties(_ chunks: [String: [String: Any]]...) -> [String: [String: Any]] {
        chunks.reduce(into: [:]) { merged, chunk in
            merged.merge(chunk) { _, new in new }
        }
    }

    private static func objectSchema(
        properties: [String: [String: Any]] = [:],
        required: [String] = []
    ) -> [String: Any] {
        var dict: [String: Any] = ["type": "object"]
        if !properties.isEmpty {
            dict["properties"] = properties
        }
        if !required.isEmpty {
            dict["required"] = required
        }
        return dict
    }
}

extension AgentTool {
    var mcpSchemaValue: Value {
        Self.valueFromJSON(inputSchema)
    }

    private static func valueFromJSON(_ any: Any) -> Value {
        switch any {
        case let v as Value: return v
        case let s as String: return .string(s)
        case let b as Bool: return .bool(b)
        case let i as Int: return .int(i)
        case let d as Double: return .double(d)
        case let arr as [Any]: return .array(arr.map(valueFromJSON))
        case let dict as [String: Any]:
            var out: [String: Value] = [:]
            out.reserveCapacity(dict.count)
            for (k, v) in dict { out[k] = valueFromJSON(v) }
            return .object(out)
        default: return .null
        }
    }
}

enum ToolArgsBridge {
    static func argsFromMCP(_ args: [String: Value]) -> [String: Any] {
        var out: [String: Any] = [:]
        out.reserveCapacity(args.count)
        for (k, v) in args { out[k] = anyFromValue(v) }
        return out
    }

    static func anyFromValue(_ v: Value) -> Any {
        switch v {
        case .null: return NSNull()
        case .bool(let b): return b
        case .int(let i): return i
        case .double(let d): return d
        case .string(let s): return s
        case .data(_, let d): return d
        case .array(let arr): return arr.map(anyFromValue)
        case .object(let obj):
            var out: [String: Any] = [:]
            out.reserveCapacity(obj.count)
            for (k, v) in obj { out[k] = anyFromValue(v) }
            return out
        }
    }
}
