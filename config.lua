-- AC8RealTimeRank configuration
return {
    -- HUD refresh interval in milliseconds (game thread).
    UpdateIntervalMs = 200,

    -- true:  Evaluate Rank & S% using RankScore = round((Score + LiveTimeBonus) * CheckpointMultiplier)
    --        (matches the game's actual post-mission Clear Rank calculation).
    -- false: Compare raw Score directly against the S-Rank border.
    IncludeTimeBonus = true,

    -- Line 2: Live Time Bonus, deduction window, and remaining points needed for S.
    ShowDetailLine = true,

    -- Line 4: Live TGT remaining / total counter for the current phase (auto-hidden when 0 TGTs).
    ShowTgtLine = true,

    -- Special mission conditions and Extermination difficulty quotas.
    ShowSpecialLine = true,

    -- Append raw Score percentage alongside projected S% on Line 1 when IncludeTimeBonus is true.
    ShowRawScorePercent = false,

    -- Font size multiplier relative to native ScoreText font size (fallback 24 if unreadable).
    FontSizeScale = 1.0,

    -- Set > 0 to force an exact font size instead of scaling ScoreText.
    OverrideFontSize = 0,

    -- Subtle dark outline size (px) for readability over bright sky; set 0 to disable.
    TextOutlineSize = 1,

    -- Vertical spacing (Slate units).
    TopMargin = 14.0,
    LineSpacing = 4.0,

    -- Color-code Rank line (Gold=S, Cyan=A, Green=B, Yellow=C, Orange=D/E).
    UseDynamicRankColors = true,

    -- Write diagnostic information to UE4SS.log.
    DebugLog = false,
}
