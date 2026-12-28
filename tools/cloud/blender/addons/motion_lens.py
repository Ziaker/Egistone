import os
import sys

_AQUI = os.path.dirname(os.path.abspath(__file__))
if _AQUI not in sys.path:
    sys.path.insert(0, _AQUI)

from motion_lens_parts.version import VERSION, VERSION_TEXT  # noqa: E402,F401


bl_info = {
    "name": "Motion Lens (Arenamon)",
    "author": "Arenamon",
    "version": VERSION,
    "blender": (5, 0, 0),
    "location": "View3D > Sidebar > Motion Lens",
    "description": "Analise de personagens e de arremessos (gesto + voo), score 0-100, auto-fix reversivel, overlay GPU, DTW e dashboard",
    "category": "Animation",
}

import bpy  # noqa: E402,F401

# API pública e reexportações de compatibilidade (retrocompatível com a v1.0 e a v0.4.1)
from motion_lens_parts.models import (  # noqa: E402,F401
    AnalysisResult,
    BoneRoleMatch,
    CategoryScore,
    FixProposal,
    FixStepLog,
    Issue,
    RigMap,
)
from motion_lens_parts.rig_resolver import (  # noqa: E402,F401
    CORE_ROLES,
    RIG_PRESETS,
    parse_mapping,
    resolve_rig,
    resolve_single_bone,
)
from motion_lens_parts.sampler import (  # noqa: E402,F401
    SampleBuffer,
    clear_sample_cache,
    fast_mesh_min_z,
    iter_action_fcurves,
    register_live_sampler_handler,
    sample_motion,
    unregister_live_sampler_handler,
)
from motion_lens_parts.profiles import (  # noqa: E402,F401
    ARCHETYPE_OVERRIDES,
    DEFAULT_THRESHOLDS,
    PROFILE_ITEMS,
    apply_preset_to_scene,
    resolve_thresholds,
)
from motion_lens_parts.scoring import compute_scores  # noqa: E402,F401
from motion_lens_parts.common import (  # noqa: E402,F401
    DEFAULT_ROLES,
    EXTRA_ROLES,
    GHOST_COLL,
    GRAPH_COLORS,
    PROFILE_KEYS,
    REPORT_TEXT,
    SKELETON_EDGES,
    TEMP_COLL,
    TRAIL_COLL,
    Target,
    _action_keyed_frames,
    _armature,
    _clear_collection,
    _collection,
    _color,
    _context,
    _ensure_output_dir,
    _material,
    _median_mad,
    _mesh_min_z,
    _meshes_of,
    _parse_frames,
    _parse_mapping,
    _point_segment_distance_2d,
    _remove_object_and_data,
    _resolve_bone,
    _restore_frame,
    _safe_angle,
    _segment_distance,
    _severity,
    _world_point,
    clear_generated,
    resolve_target,
)
from motion_lens_parts.contract import (  # noqa: E402,F401
    _load_json_value,
    check_contract,
    get_allowed_scale_frames_by_bone,
    load_contract,
    load_profile,
    save_profile,
)
from motion_lens_parts.analysis import (  # noqa: E402,F401
    analyze_motion,
    build_report,
    clear_last_analysis,
    get_last_analysis,
)
from motion_lens_parts.throw.analyze import (  # noqa: E402,F401
    analyze_file,
    analyze_set,
    analyze_track as analyze_throw,
)
from motion_lens_parts.throw.blender_io import (  # noqa: E402,F401
    import_gesture as import_gesture_file,
    save_gesture,
    scene_from_track,
    track_from_object,
)
from motion_lens_parts.throw.recipe import (  # noqa: E402,F401
    Recipe,
)
from motion_lens_parts.throw.recipe_blender import (  # noqa: E402,F401
    actions_to_recipe,
    bake_gesture,
    bake_preview,
    recipe_actions,
    recipe_to_actions,
)
from motion_lens_parts.trajectory import MotionTrack, load_gesture_tracks, track_to_rows  # noqa: E402,F401
from motion_lens_parts.prop_limits import PROP_LIMITS  # noqa: E402,F401
from motion_lens_parts.prop_source import sample_track  # noqa: E402,F401
from motion_lens_parts.prop_analysis import (  # noqa: E402,F401
    analyze_track as analyze_prop_track,
    analyze_tracks,
    build_prop_report,
)
from motion_lens_parts.gesture_import import import_gesture as import_gesture_tracks  # noqa: E402,F401
from motion_lens_parts.evidence import build_evidence  # noqa: E402,F401
from motion_lens_parts.prop_selftest import run_self_test  # noqa: E402,F401
from motion_lens_parts.color_analysis import (  # noqa: E402,F401
    analyze_color_animation,
    clear_color_cache,
    discover_color_sources,
)
from motion_lens_parts.texture_fx import (  # noqa: E402,F401
    TEXTURE_FX_PRESETS,
    analyze_opacity_animation,
    apply_texture_fx_preset,
    fix_opacity_loop,
)
from motion_lens_parts.fixes import (  # noqa: E402,F401
    FIX_HANDLERS,
    accept_preview_fix,
    apply_single_fix,
    clear_preview_session,
    get_preview_session,
    list_fix_proposals,
    preview_fix,
    reject_preview_fix,
    run_closed_loop_optimizer,
)
from motion_lens_parts.dtw import (  # noqa: E402,F401
    compare_with_dtw,
    compute_dtw_alignment,
    load_external_pose_track,
    retarget_timing_from_reference,
    run_dtw_report,
)
from motion_lens_parts.graphs import (  # noqa: E402,F401
    FONT,
    _draw_line,
    _draw_text,
    _set_pixel,
    np_draw_line,
    np_draw_text,
    render_graphs,
)
from motion_lens_parts.sheets import (  # noqa: E402,F401
    _bounds_for_frames,
    _camera_for_view,
    _capture_skeleton_frames,
    _evaluated_bounds,
    render_contact_sheet,
    render_skeleton_sheet,
)
from motion_lens_parts.comparison import (  # noqa: E402,F401
    _metrics_from_analysis,
    _sample_action,
    compare_actions,
    compare_actions_data,
    compare_baseline,
    render_pose_diff_heatmap,
    render_reference_overlay_sheet,
    save_baseline,
)
from motion_lens_parts.dashboard import (  # noqa: E402,F401
    image_to_data_uri,
    render_interactive_dashboard_html,
)
from motion_lens_parts.report import (  # noqa: E402,F401
    _image_data_uri,
    build_html_report,
)
from motion_lens_parts.ghosts import (  # noqa: E402,F401
    _octahedron_mesh,
    create_ghosts,
    create_trails,
    write_report,
)
from motion_lens_parts.viewport_overlay import (  # noqa: E402,F401
    clear_overlay_caches,
    ensure_overlay_handlers,
    register_live_overlay,
    remove_overlay_handlers,
    tag_redraw_all_view3d,
)
from motion_lens_parts.operators import (  # noqa: E402,F401
    ML_OT_accept_fix,
    ML_OT_ai_improve_animation,
    ML_OT_analyze,
    ML_OT_analyze_color,
    ML_OT_analyze_opacity,
    ML_OT_apply_texture_fx,
    ML_OT_fix_opacity_loop,
    ML_OT_analyze_exaggeration,
    ML_OT_apply_fix,
    ML_OT_apply_impact,
    ML_OT_apply_preset,
    ML_OT_auto_detect_rig,
    ML_OT_check_baseline,
    ML_OT_clear,
    ML_OT_contact_sheet,
    ML_OT_create_exaggeration_variants,
    ML_OT_create_smear,
    ML_OT_dtw_compare,
    ML_OT_exaggeration_report,
    ML_OT_ghosts,
    ML_OT_graphs,
    ML_OT_html_report,
    ML_OT_hud_interact,
    ML_OT_bake_recipe,
    ML_OT_import_gesture,
    ML_OT_recipe_from_actions,
    ML_OT_recipe_to_actions,
    ML_OT_jump_to_issue,
    ML_OT_load_profile,
    ML_OT_match_reference_timing,
    ML_OT_optimize_closed_loop,
    ML_OT_pose_diff,
    ML_OT_preview_fix,
    ML_OT_reference_overlay,
    ML_OT_reject_fix,
    ML_OT_report,
    ML_OT_save_baseline,
    ML_OT_save_profile,
    ML_OT_silhouette_sheet,
    ML_OT_skeleton_sheet,
    ML_OT_strike,
    ML_OT_toggle_overlay,
    ML_OT_trails,
)
from motion_lens_parts.strikes import (  # noqa: E402,F401
    STRIKE_TEXT,
    _action_fcurves,
    _strike_samples,
    analyze_strike,
    apply_impact,
)
from motion_lens_parts.exaggeration import (  # noqa: E402,F401
    COLLECTION as EXAGGERATION_COLL,
    PRESETS as SMEAR_PRESETS,
    analyze_exaggeration,
    build_agent_exaggeration_report,
    clear_exaggeration_generated,
    create_exaggeration_variants,
    create_smear_meshes,
    run_agent_animation_pipeline,
)
from motion_lens_parts.squash_blender import (  # noqa: E402,F401
    audit as audit_squash,
    clear as clear_squash,
    create as create_squash,
)
from motion_lens_parts.torn_smear import clear_torn_smear, create_torn_smear  # noqa: E402,F401
from motion_lens_parts.video_blender import clear_video_marks, place_video_marks, read_video  # noqa: E402,F401
# Reexportações públicas do Motion Lens 2.0 (sem custo pesado de import)
from motion_lens_parts.ai_pipeline import run_ai_pipeline  # noqa: E402,F401
from motion_lens_parts.audio_beats import detect_audio_beats, detect_wav_beats, read_wav_mono, snap_frames_to_beats  # noqa: E402,F401
from motion_lens_parts.ballistics import analyze_ballistics  # noqa: E402,F401
from motion_lens_parts.calibration import (  # noqa: E402,F401
    apply_calibration_to_issues,
    apply_calibration_to_thresholds,
    confirm_calibration,
    import_verdict_file,
    load_calibration,
    record_verdict,
    save_calibration,
)
from motion_lens_parts.export_hygiene import audit_export_hygiene, check_export_hygiene_records  # noqa: E402,F401
from motion_lens_parts.game_pack import build_game_pack, export_game_pack_blender, verify_pack_parity  # noqa: E402,F401
from motion_lens_parts.motion_synth import synthesize_action, synthesize_motion_curves  # noqa: E402,F401
from motion_lens_parts.review_page import build_creator_review_html  # noqa: E402,F401
from motion_lens_parts.secondary_spring import SPRING_PRESETS, solve_spring_chain  # noqa: E402,F401
from motion_lens_parts.ui import (  # noqa: E402,F401
    ML_PT_color,
    ML_PT_compare,
    ML_PT_export,
    ML_PT_issues,
    ML_PT_overlay,
    ML_PT_panel,
    ML_PT_settings,
    ML_PT_strike_exag,
    ML_PT_throw,
    PROPERTIES,
    classes,
)


def analyze_track(track, *args, **kwargs):
    """Analisa uma trilha. A de `load_gesture_tracks` devolve as medidas do prop-audit; a de `track_from_object`, um ThrowReport."""
    return (analyze_prop_track if isinstance(track, MotionTrack) else analyze_throw)(track, *args, **kwargs)


def import_gesture(*args, **kwargs):
    """Gravação -> cena. Aceita `(contexto, trilhas)`, do prop-audit, ou `(caminho do JSON, contexto, trecho do nome)`."""
    from_file = isinstance(args[0], (str, os.PathLike)) if args else "path" in kwargs
    return (import_gesture_file if from_file else import_gesture_tracks)(*args, **kwargs)


@bpy.app.handlers.persistent
def _on_file_load_post(*_args):
    clear_sample_cache()
    clear_color_cache()
    clear_last_analysis()
    clear_preview_session()
    clear_overlay_caches()


def register():
    for cls in classes:
        bpy.utils.register_class(cls)
    for name, prop in PROPERTIES.items():
        setattr(bpy.types.Scene, name, prop)
    register_live_sampler_handler()
    register_live_overlay()
    if _on_file_load_post not in bpy.app.handlers.load_post:
        bpy.app.handlers.load_post.append(_on_file_load_post)


def unregister():
    if _on_file_load_post in bpy.app.handlers.load_post:
        bpy.app.handlers.load_post.remove(_on_file_load_post)
    remove_overlay_handlers()
    unregister_live_sampler_handler()
    clear_sample_cache()
    clear_color_cache()
    clear_last_analysis()
    clear_preview_session()
    for name in PROPERTIES:
        if hasattr(bpy.types.Scene, name):
            delattr(bpy.types.Scene, name)
    for cls in reversed(classes):
        bpy.utils.unregister_class(cls)


if __name__ == "__main__":
    register()
