"""Strength estimates shared by every analytics surface."""
from __future__ import annotations

# Epley is only meaningful for low-to-moderate reps; past this the estimate is noise.
MAX_ONE_RM_REPS = 30


def estimate_one_rm(weight_kg: float, reps: int) -> float:
    """Epley estimated 1RM, falling back to the lifted weight outside the valid rep range."""
    if weight_kg > 0 and 0 < reps <= MAX_ONE_RM_REPS:
        return weight_kg * (1 + reps / 30)
    return weight_kg
