// =====================================================================
//  Flat project box for an L298N motor driver + 3S LiPo
//
//  Square outside, filleted inside: the corners are solid material
//  rather than separate bosses, and the four lid screws go straight
//  through that material. Flat empty floor, flat empty lid.
//  Wires leave through one rectangular slot in the end wall.
//
//  Units: mm.  Both parts print flat, no supports.
//
//  part = "box" | "lid" | "both" | "fit"   ("fit" = check view, not for printing)
// =====================================================================

part = "both";

// ---------------------------------------------------------------------
//  Shell
// ---------------------------------------------------------------------
wall      = 3.0;    // side walls
floor_t   = 3.0;
lid_t     = 3.0;
fillet    = 9.0;    // inside corner radius; this is what the screws go into

// ---------------------------------------------------------------------
//  Contents.  MEASURE YOUR PACK over the shrink wrap and correct these.
// ---------------------------------------------------------------------
pcb_x      = 43;    // L298N board
pcb_y      = 43;
pcb_t      = 1.6;
pcb_tall   = 27;    // heatsink height above the PCB
pcb_clear  = 4.0;   // clearance each side of the board

batt_x     = 105;   // LiPo, lying flat
batt_y     = 34;
batt_z     = 25;

tape_allow = 1.0;   // thickness of the double-sided tape under the board
top_clear  = 1.5;   // air above the heatsink

// ---------------------------------------------------------------------
//  Wire exit: one rectangular slot in the end wall, beside the board
// ---------------------------------------------------------------------
slot_w     = 30;
slot_h     = 10;
slot_r     = 2;     // corner radius of the slot

// ---------------------------------------------------------------------
//  Layout along the length
// ---------------------------------------------------------------------
wire_zone  = 12;    // between the slot wall and the board, for the wire bend
mid_gap    = 4;     // between board and battery
end_gap    = 2;     // past the battery

// ---------------------------------------------------------------------
//  Screws, M3, one per corner
// ---------------------------------------------------------------------
screw_in   = 3.3;   // hole centre, inset from each outer face
box_pilot  = 2.5;   // in the box: pilot for an M3 self-tapping screw
lid_hole   = 3.2;   // in the lid: clearance for an M3 shank
lid_cs     = 6.0;   // head relief diameter
lid_cs_d   = 1.5;
tap_depth  = 12;

// ---------------------------------------------------------------------
//  Options
// ---------------------------------------------------------------------
vents      = false; // cooling slots in the two long walls, beside the board
lip_h      = 2.0;   // locating lip on the lid underside
lip_w      = 2.0;
lip_clear  = 0.3;

$fn = 72;
eps = 0.01;

// ---------------------------------------------------------------------
//  Derived
// ---------------------------------------------------------------------
cav_x  = wire_zone + pcb_x + mid_gap + batt_x + end_gap;
cav_y  = max(pcb_y + 2*pcb_clear, batt_y + 2*pcb_clear);
cav_z  = tape_allow + pcb_t + pcb_tall + top_clear;

body_x = cav_x + 2*wall;
body_y = cav_y + 2*wall;
body_z = floor_t + cav_z;

x0      = -cav_x/2;
pcb_cx  = x0 + wire_zone + pcb_x/2;
batt_cx = x0 + wire_zone + pcb_x + mid_gap + batt_x/2;

screw_x = body_x/2 - screw_in;
screw_y = body_y/2 - screw_in;
slot_cz = floor_t + cav_z/2;

// how much material sits between a screw and the filleted inner surface
fil_cx  = cav_x/2 - fillet;
fil_cy  = cav_y/2 - fillet;
meat_in = sqrt(pow(screw_x - fil_cx, 2) + pow(screw_y - fil_cy, 2)) - fillet;

echo(str("box   ", body_x, " x ", body_y, " x ", body_z,
         "   (lid adds ", lid_t, ")"));
echo(str("cavity ", cav_x, " x ", cav_y, " x ", cav_z,
         ", inside corner radius ", fillet));
echo(str("slot ", slot_w, " x ", slot_h, ", ", slot_cz - slot_h/2 - floor_t,
         " above the floor, ", body_z - slot_cz - slot_h/2, " below the rim"));
echo(str("check: screw to outer face ", screw_in - box_pilot/2,
         " | screw to inner surface ", meat_in - box_pilot/2,
         " | slot edge to fillet ", (cav_y/2 - fillet) - slot_w/2,
         " | battery to end wall ", cav_x/2 - (batt_cx + batt_x/2)));

// ---------------------------------------------------------------------
//  Rounded rectangle prism
// ---------------------------------------------------------------------
module rrect(sx, sy, r, h) {
    hull()
        for (ax = [-1, 1], ay = [-1, 1])
            translate([ax*(sx/2 - r), ay*(sy/2 - r), 0])
                cylinder(r = r, h = h);
}

module slot_cut(len) {
    hull()
        for (sy = [-1, 1], sz = [-1, 1])
            translate([0, sy*(slot_w/2 - slot_r), sz*(slot_h/2 - slot_r)])
                rotate([0, 90, 0])
                    cylinder(r = slot_r, h = len);
}

module vent_slots() {
    if (vents)
        for (sy = [-1, 1])
            for (i = [-1 : 1])
                translate([pcb_cx + i*11, sy*body_y/2, slot_cz])
                    rotate([90, 0, 0])
                        hull() {
                            translate([0, -8, 0])
                                cylinder(d = 2.5, h = wall + 2, center = true);
                            translate([0,  8, 0])
                                cylinder(d = 2.5, h = wall + 2, center = true);
                        }
}

// ---------------------------------------------------------------------
//  Box: plain rectangle outside, filleted cavity inside, nothing else
// ---------------------------------------------------------------------
module box() {
    difference() {
        translate([0, 0, body_z/2])
            cube([body_x, body_y, body_z], center = true);

        translate([0, 0, floor_t])
            rrect(cav_x, cav_y, fillet, cav_z + eps);

        for (sx = [-1, 1], sy = [-1, 1])
            translate([sx*screw_x, sy*screw_y, body_z - tap_depth])
                cylinder(d = box_pilot, h = tap_depth + eps);

        translate([-body_x/2 - 1, 0, slot_cz])
            slot_cut(wall + 2 + eps);

        vent_slots();
    }
}

// ---------------------------------------------------------------------
//  Lid: plain plate, locating lip, four screw holes
// ---------------------------------------------------------------------
module lid() {
    difference() {
        union() {
            translate([0, 0, lid_t/2])
                cube([body_x, body_y, lid_t], center = true);
            // lip, buried 0.5 into the plate so the two fuse
            translate([0, 0, lid_t - 0.5]) difference() {
                rrect(cav_x - 2*lip_clear, cav_y - 2*lip_clear,
                      fillet - lip_clear, lip_h + 0.5);
                translate([0, 0, -eps])
                    rrect(cav_x - 2*lip_clear - 2*lip_w,
                          cav_y - 2*lip_clear - 2*lip_w,
                          max(fillet - lip_clear - lip_w, 0.5),
                          lip_h + 0.5 + 2*eps);
            }
        }
        for (sx = [-1, 1], sy = [-1, 1])
            translate([sx*screw_x, sy*screw_y, -eps]) {
                cylinder(d = lid_hole, h = lid_t + 2*eps);
                cylinder(d = lid_cs,   h = lid_cs_d + eps);
            }
    }
}

// ---------------------------------------------------------------------
module fit_check() {
    color("lightgrey", 0.3) box();
    color("steelblue", 0.45) translate([0, 0, body_z]) lid();
    color("red", 0.5)
        translate([batt_cx, 0, floor_t + batt_z/2])
            cube([batt_x, batt_y, batt_z], center = true);
    color("green", 0.6)
        translate([pcb_cx, 0, floor_t + tape_allow + pcb_t/2])
            cube([pcb_x, pcb_y, pcb_t], center = true);
    color("dimgrey", 0.5)
        translate([pcb_cx, 0, floor_t + tape_allow + pcb_t + pcb_tall/2])
            cube([pcb_x - 8, pcb_y - 8, pcb_tall], center = true);
}

// ---------------------------------------------------------------------
if      (part == "box") box();
else if (part == "lid") lid();
else if (part == "fit") fit_check();
else {
    box();
    translate([0, body_y + 6, 0]) lid();
}
