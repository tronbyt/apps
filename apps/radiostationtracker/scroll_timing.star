"""Schedule sequential or overlapping marquees within a frame budget."""

def scroll_priority(widths, viewport):
    """Schedule track fields in display order, followed by the header."""
    if not widths:
        return []
    return [i for i in list(range(1, len(widths))) + [0] if widths[i] > viewport]

def scroll_stop(cycle_frames, visible_frames, start_frame, motion_budget):
    """Stop on complete text, or after a full wrap if there is time."""
    period = cycle_frames - 1
    movement = min(period, max(0, motion_budget - start_frame - 1))
    if movement < period:
        movement = min(movement, visible_frames - 1)
    return movement

def scroll_delays(cycle_frames, visible_frames, budget_frames, initial_delay = 50):
    """Return start frames, preserving the full sequential cycles when they fit.

    A nonpositive budget is unbounded. When full cycles do not fit, scale
    the normal stagger so every line can reveal its original text by the
    deadline where possible. If even the longest line cannot fit, start all
    immediately; the display time itself must then be increased to see it all.
    """
    if not cycle_frames:
        return []
    total = 0
    for duration in cycle_frames:
        total += duration
    if budget_frames <= 0 or initial_delay + total <= budget_frames:
        result = []
        elapsed = initial_delay
        for duration in cycle_frames:
            result.append(elapsed)
            elapsed += duration
        return result
    longest = max(visible_frames)
    if longest >= budget_frames:
        return [0 for _ in cycle_frames]
    pause = min(initial_delay, budget_frames - longest)
    scale = 1000000
    elapsed = 0
    for i in range(len(cycle_frames)):
        if elapsed:
            scale = min(scale, max(0, budget_frames - pause - visible_frames[i]) * 1000000 // elapsed)
        elapsed += cycle_frames[i]
    result = []
    elapsed = 0
    for duration in cycle_frames:
        result.append(pause + elapsed * scale // 1000000)
        elapsed += duration
    return result
