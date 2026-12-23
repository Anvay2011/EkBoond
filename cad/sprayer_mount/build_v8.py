"""
Ek Boond - weed-sensing sprayer camera module.   v8
XIAO ESP32-S3 Sense.  All dimensions in millimetres.

Built from Anvay's vernier-caliper measurements, 2026-11-09.

PART 1A  clamp - TOP half    (carries the tilt clevis)
PART 1B  clamp - BOTTOM half (plain strap)
         Two-piece saddle: assembles AROUND the lance at any point.
         Nothing has to slide over the nozzle.
PART 2   camera enclosure (tab drops into the clevis, one screw sets angle)

No back cover - the rear is open, the board is potted with hot glue.

Axis convention:
    X = along the lance, +X = downstream (flow direction = camera view)
    Y = tilt pivot axis
    Z = radially out from the pipe
"""
import numpy as np, trimesh
from manifold3d import Manifold, CrossSection

SEG = 128

# ============================================================================
# MEASURED INPUTS                                      (source: caliper, 09 Nov)
# ============================================================================
PIPE_OD      = 22.0   # lance OD at the clamp position
PLAIN_LEN    = 16.0   # length of plain pipe available -> clamp must be shorter
STACK_W      = 17.8   # XIAO PCB width   (short edge)
STACK_H      = 21.6   # XIAO PCB length  (long edge)
TOTAL_DEPTH  = 27.0   # perfboard front face -> front of lens barrel
LENS_DIA     =  7.0   # lens barrel OD
PCB_T        =  1.0   # perfboard thickness
PITCH        =  2.54  # perfboard hole pitch (confirmed: 7 gaps over 18 mm)

# ASSUMPTION, flagged to Anvay: camera module sits flush with the USB-C edge
# of the XIAO and is ~8 mm tall, so the lens centre is ~4 mm in from that edge.
# The 10 mm aperture gives +/-1.5 mm of slack on a 7 mm barrel, so an error of
# up to 1.5 mm here still cannot block the lens.  Verify on the A4 sheet.
LENS_FROM_EDGE = 4.0

# ============================================================================
# PARAMETERS
# ============================================================================
# --- two-piece saddle clamp -------------------------------------------------
PIPE_CLEAR   =  0.0   # bore == nominal OD; the halves close onto the pipe
CLAMP_WALL   =  4.0
CLAMP_LEN    = 15.0   # < PLAIN_LEN so it never rides onto the ridges
PART_GAP     =  0.5   # per half -> 1.0 mm total at the parting plane
EAR_OUT      = 11.0   # how far the bolt flange reaches past the collar
EAR_T        =  5.0   # per half (nut pocket needs material above it)
NUT_AF       =  6.0   # M3 nut AF is 5.5; FDM holes print 0.1-0.3 under,
                      # so 5.6 would not accept the nut.  6.0 drops in.
NUT_DEPTH    =  2.6

# --- tilt joint (shared by clamp top half and the box) ----------------------
PIVOT_Z      = 26.0   # pivot height above the pipe axis
JOINT_T      =  6.0
JOINT_CLR    =  0.4   # 0.3 leaves ~0.1/side once printed; 0.4 still snug
JOINT_R      =  7.0
SCREW_CLEAR  =  3.4   # M3 clearance
SCREW_PILOT  =  2.5   # M3 self-tap pilot in plastic

# --- perfboard carrier ------------------------------------------------------
# Sized in HOLES so it cuts cleanly off a 2.54 grid.
PCB_COLS     =  8     # across  (Y)
PCB_ROWS     = 15     # along   (Z)  - odd, so there is a true centre row
SCREW_COLSEP =  5     # screw columns are 5 pitches apart  -> +/- 6.35
SCREW_ROWSEP = 12     # screw rows are 12 pitches apart     -> +/- 15.24
BOXSCR_PIL   =  2.2   # M2.5 self-tap pilot (2.1 prints ~1.9 -> splits boss)
PCB_CLR      =  0.6

# --- box shell --------------------------------------------------------------
WALL         =  2.4   # 6 perimeters at 0.4
APER_D       = 10.0   # generous: 7 mm barrel + 1.5 mm slack all round
APER_FLARE   = 16.0
VISOR_LEN    =  3.0
VISOR_T      =  2.0
BOSS_R       =  3.0
GUSSET       =  3.0   # how far the corner fill reaches back from a post
CAM_DOWNSTR  = True

# ============================================================================
# derived
# ============================================================================
PCB_Y    = PCB_COLS * PITCH                 # 20.32
PCB_Z    = PCB_ROWS * PITCH                 # 38.10
SCREW_SY = SCREW_COLSEP * PITCH             # 12.70
SCREW_SZ = SCREW_ROWSEP * PITCH             # 30.48
BOSS_CY  = SCREW_SY / 2.0                   #  6.35
BOSS_CZ  = SCREW_SZ / 2.0                   # 15.24

CAV_Y = PCB_Y + 2*PCB_CLR
CAV_Z = PCB_Z + 2*PCB_CLR
BOX_Y = CAV_Y + 2*WALL
BOX_Z = CAV_Z + 2*WALL

# lens centre, as an offset from the XIAO's centre along Z (negative = toward
# the pivot, i.e. mount the XIAO with its USB-C / camera end downward)
LENS_OFF = -(STACK_H/2.0 - LENS_FROM_EDGE)  # -6.80

# box-local X, 0 = outer face of the front wall
X_LENS = WALL + 0.3
X_PCB  = X_LENS + TOTAL_DEPTH               # 29.30 front face of perfboard
BOX_X  = X_PCB + PCB_T                      # 30.30 rear of box = rear of board
TAB_PIVOT = -BOX_Z/2 - 12.0

# ============================================================================
# primitives
# ============================================================================
def box(dx, dy, dz, c=(0,0,0)):
    return Manifold.cube([dx,dy,dz], True).translate(list(c))
def cyl_z(d,h,c=(0,0,0)):
    return Manifold.cylinder(h,d/2,d/2,SEG,True).translate(list(c))
def cyl_y(d,h,c=(0,0,0)):
    return Manifold.cylinder(h,d/2,d/2,SEG,True).rotate([-90,0,0]).translate(list(c))
def cyl_x(d,h,c=(0,0,0)):
    return Manifold.cylinder(h,d/2,d/2,SEG,True).rotate([0,90,0]).translate(list(c))
def cone_z(db,dt,h,c=(0,0,0)):
    return Manifold.cylinder(h,db/2,dt/2,SEG,True).translate(list(c))
def hex_z(af,h,c=(0,0,0)):
    r = af/np.sqrt(3.0)
    a = np.linspace(0,2*np.pi,7)[:6]
    pts=[[r*np.cos(t), r*np.sin(t)] for t in a]
    return Manifold.extrude(CrossSection([pts]),h).translate([0,0,-h/2]).translate(list(c))

BORE_R   = (PIPE_OD + PIPE_CLEAR)/2.0        # 11.0
COLLAR_R = BORE_R + CLAMP_WALL               # 15.0
BOLT_Y   = COLLAR_R + 5.5                    # 20.5
EAR_Y0   = BORE_R - 3.0
EAR_Y1   = COLLAR_R + EAR_OUT                # 26.0

def _bolt_cuts(sol, half):
    """M3 through both ears; hex nut pocket in the bottom half."""
    for sy in (-BOLT_Y, BOLT_Y):
        sol -= cyl_z(SCREW_CLEAR, 40.0, (0, sy, 0))
        if half == 'bot':
            sol -= hex_z(NUT_AF, NUT_DEPTH,
                         (0, sy, -(PART_GAP + EAR_T) + NUT_DEPTH/2.0))
    return sol

# ============================================================================
# PART 1A - clamp, TOP half (with tilt clevis)
# ============================================================================
def part1_top():
    collar = cyl_x(2*COLLAR_R, CLAMP_LEN) - cyl_x(2*BORE_R, CLAMP_LEN + 4)
    ear = box(CLAMP_LEN, 2*EAR_Y1, EAR_T, (0, 0, PART_GAP + EAR_T/2.0))
    ear -= box(CLAMP_LEN + 4, 2*EAR_Y0, EAR_T + 2, (0, 0, PART_GAP + EAR_T/2.0))
    sol = collar + ear

    # tilt clevis
    arm_off = JOINT_T + JOINT_CLR
    for sy in (+arm_off, -arm_off):
        sol += (box(2*JOINT_R, JOINT_T, PIVOT_Z, (0, sy, PIVOT_Z/2))
                + cyl_y(2*JOINT_R, JOINT_T, (0, sy, PIVOT_Z)))
    ped_h = PIVOT_Z * 0.55
    sol += box(CLAMP_LEN - 1.0, 2*arm_off + JOINT_T, ped_h, (0, 0, ped_h/2))

    # keep only the top half, leaving the parting gap
    sol -= box(80, 80, 80, (0, 0, PART_GAP - 40))
    sol -= cyl_x(2*BORE_R, CLAMP_LEN + 8)          # re-cut bore
    sol = _bolt_cuts(sol, 'top')
    # pivot: clearance one arm, pilot the other
    sol -= cyl_y(SCREW_CLEAR, JOINT_T + 2, (0,  arm_off, PIVOT_Z))
    sol -= cyl_y(SCREW_PILOT, JOINT_T + 2, (0, -arm_off, PIVOT_Z))
    return sol

# ============================================================================
# PART 1B - clamp, BOTTOM half
# ============================================================================
def part1_bot():
    collar = cyl_x(2*COLLAR_R, CLAMP_LEN) - cyl_x(2*BORE_R, CLAMP_LEN + 4)
    ear = box(CLAMP_LEN, 2*EAR_Y1, EAR_T, (0, 0, -(PART_GAP + EAR_T/2.0)))
    ear -= box(CLAMP_LEN + 4, 2*EAR_Y0, EAR_T + 2, (0, 0, -(PART_GAP + EAR_T/2.0)))
    sol = collar + ear
    sol -= box(80, 80, 80, (0, 0, 40 - PART_GAP))  # keep bottom half
    sol -= cyl_x(2*BORE_R, CLAMP_LEN + 8)
    sol = _bolt_cuts(sol, 'bot')
    return sol

# ============================================================================
# PART 2 - camera box (rear open)
# ============================================================================
def part2():
    sol  = box(BOX_X, BOX_Y, BOX_Z, (BOX_X/2, 0, 0))
    sol -= box(BOX_X - WALL + 1, CAV_Y, CAV_Z, (WALL + (BOX_X - WALL + 1)/2, 0, 0))

    # lens aperture: flared cone outside + straight bore overshooting inward
    cut  = cone_z(APER_FLARE, APER_D, WALL + 0.8).rotate([0,90,0]) \
             .translate([WALL/2 - 0.2, 0, LENS_OFF])
    cut += cyl_x(APER_D, 6.0, (WALL + 2.0, 0, LENS_OFF))
    sol -= cut

    # visor: a brow over the lens only, so the FOV stays open
    # the ring OVERLAPS the front wall by 0.6 mm - ending it exactly on the
    # face is tangent, which leaves a zero-volume sliver and an open mesh.
    vis  = cyl_x(APER_FLARE + 2.0 + 2*VISOR_T, VISOR_LEN + 0.6,
                 (-VISOR_LEN/2 + 0.3, 0, LENS_OFF))
    vis -= cyl_x(APER_FLARE + 2.0, VISOR_LEN + 4, (-VISOR_LEN/2, 0, LENS_OFF))
    vis -= box(VISOR_LEN + 2, APER_FLARE + 4*VISOR_T, APER_FLARE + 4*VISOR_T,
               (-VISOR_LEN/2, 0, LENS_OFF - (APER_FLARE + 4*VISOR_T)/2))
    sol += vis

    # four bosses, rooted in the camera wall, running back to the perfboard
    b0, b1 = 1.0, X_PCB
    for sy in (-BOSS_CY, BOSS_CY):
        for sz in (-BOSS_CZ, BOSS_CZ):
            # root the boss 1 mm INSIDE the front wall - starting it exactly
            # on the inner wall face is tangent, and the boss ends up as a
            # separate floating body instead of fusing to the shell.
            sol += cyl_x(2*BOSS_R, b1 - b0, ((b0 + b1)/2, sy, sz))
    # ---- corner gussets ------------------------------------------------
    # The posts used to be free-standing 27 mm cantilevers rooted only at the
    # camera wall - 1.9 mm of plastic around the hole, layer lines across the
    # bending axis.  They snapped.  Each post is now filled out to BOTH
    # adjacent cavity walls over its whole length, so it is a corner column
    # braced in two directions instead of a pin.  It also means every layer is
    # ONE connected outline instead of five islands, which kills most of the
    # travel moves that were causing the stringing.
    for sy in (-BOSS_CY, BOSS_CY):
        for sz in (-BOSS_CZ, BOSS_CZ):
            ky, kz = (1.0 if sy > 0 else -1.0), (1.0 if sz > 0 else -1.0)
            y0, y1 = sy - ky*GUSSET, ky*(CAV_Y/2 + 1.0)   # +1 overlaps the
            z0, z1 = sz - kz*GUSSET, kz*(CAV_Z/2 + 1.0)   # wall, never tangent
            sol += box(b1 - b0, abs(y1 - y0), abs(z1 - z0),
                       ((b0 + b1)/2, (y0 + y1)/2, (z0 + z1)/2))

    sol -= box(BOX_X - WALL + 1, CAV_Y, CAV_Z, (WALL + (BOX_X - WALL + 1)/2, 0, 0)) \
           - box(BOX_X, BOX_Y, BOX_Z, (BOX_X/2, 0, 0))      # keep bosses inside
    for sy in (-BOSS_CY, BOSS_CY):
        for sz in (-BOSS_CZ, BOSS_CZ):
            # blind pilot: starts 1 mm INSIDE the boss (not tangent to the
            # inner wall face, which is a degenerate boolean) and runs out
            # past the rear.  Leaves the camera wall solid.
            p0, p1 = WALL + 1.0, X_PCB + 2.0
            sol -= cyl_x(BOXSCR_PIL, p1 - p0, ((p0 + p1)/2, sy, sz))

    # tilt tab
    tab_top = -BOX_Z/2 + 1.5
    sol += (box(2*JOINT_R, JOINT_T, tab_top - TAB_PIVOT,
                (BOX_X/2, 0, (TAB_PIVOT + tab_top)/2))
            + cyl_y(2*JOINT_R, JOINT_T, (BOX_X/2, 0, TAB_PIVOT)))
    sol -= cyl_y(SCREW_CLEAR, JOINT_T + 2, (BOX_X/2, 0, TAB_PIVOT))

    if CAM_DOWNSTR:
        sol = sol.mirror([1,0,0]).translate([BOX_X, 0, 0])
    return sol

# ============================================================================
def save(solid, path):
    m = solid.to_mesh()
    tm = trimesh.Trimesh(np.asarray(m.vert_properties)[:,:3],
                         np.asarray(m.tri_verts), process=False)
    tm.merge_vertices()
    parts = [c for c in tm.split(only_watertight=False) if abs(c.volume) > 0.01]
    if parts:
        tm = trimesh.util.concatenate(parts) if len(parts) > 1 else parts[0]
    tm.merge_vertices(); tm.fix_normals()
    tm.export(path)
    print(f"{path.split('/')[-1]:30s} watertight={str(tm.is_watertight):5s} "
          f"bodies={tm.body_count} vol={tm.volume/1000:6.2f}cm3 "
          f"bbox={np.round(tm.extents,2)}")
    return tm

if __name__ == "__main__":
    import os
    d = os.path.dirname(os.path.abspath(__file__))
    save(part1_top(), f"{d}/1A_clamp_top.stl")
    save(part1_bot(), f"{d}/1B_clamp_bottom.stl")
    save(part2(),     f"{d}/2_camera_box.stl")
    print()
    print(f"  perfboard cut      {PCB_COLS} x {PCB_ROWS} holes = "
          f"{PCB_Y:.2f} x {PCB_Z:.2f} mm")
    print(f"  screw centres      +/-{BOSS_CY:.2f} (Y)  +/-{BOSS_CZ:.2f} (Z)")
    print(f"  boss inner edge    {BOSS_CZ-BOSS_R:.2f} vs XIAO half-height "
          f"{STACK_H/2:.2f}  -> clearance {BOSS_CZ-BOSS_R-STACK_H/2:.2f} mm")
    print(f"  boss outer edge    {BOSS_CZ+BOSS_R:.2f} vs cavity half "
          f"{CAV_Z/2:.2f}  -> margin {CAV_Z/2-BOSS_CZ-BOSS_R:.2f} mm")
    print(f"  lens centre        {LENS_OFF:.2f} from board centre; "
          f"aperture {APER_D} vs barrel {LENS_DIA} -> slack "
          f"{(APER_D-LENS_DIA)/2:.2f} mm/side")
    print(f"  box outer          {BOX_X:.2f} x {BOX_Y:.2f} x {BOX_Z:.2f}")
