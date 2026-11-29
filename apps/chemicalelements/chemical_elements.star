"""
Applet: Chemical Elements
Summary: Chemical Element Details
Description: Displays chemical element details.
Author: Robert Ison
"""

load("math.star", "math")
load("random.star", "random")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("time.star", "time")

def round(value):
    if value >= 0:
        return int(value + 0.5)
    return -int(-value + 0.5)

def is_square():
    """True on a 64x64 panel.

    Panels are told apart by SHAPE, never by size: the 128x64 wide panel is
    also 64 tall.
    """
    w, h = canvas.size()
    return h == w

def center_on_square(child, width = None, height = None):
    """Centre `child` on the square (64x64); other panels get it unchanged.

    A scene hand-laid for 64x32 passes its size so the Box that centres it
    has the scene's bounds rather than the panel's.
    """
    if not is_square():
        return child
    if width != None and height != None:
        child = render.Box(width = width, height = height, child = child)
    return render.Box(width = canvas.width(), height = canvas.height(), child = child)

DEFAULT_TIMEZONE = "America/New_York"

CATEGORY_COLORS = {
    "Nonmetal": "aec6cf",
    "Noble Gas": "bf00ff",
    "Alkali Metal": "ff0000",
    "Alkaline Earth": "ffa500",
    "Metalloid": "006f86",
    "Halogen": "800080",
    "Basic Metal": "008000",
    "Transition Metal": "ffffbf",
    "Lanthanoid": "22b14c",
    "Actinoid": "013220",
}

ELEMENTS = [
    {
        "AtomicNumber": 1,
        "Symbol": "H",
        "Group": "1",
        "Period": 1,
        "Name": "Hydrogen",
        "Mass": 1.008,
        "MeltingPoint": -259.1,
        "BoilingPoint": -252.9,
        "StateRoomTemp": "Gas",
        "Type": "Nonmetal",
    },
    {
        "AtomicNumber": 2,
        "Symbol": "He",
        "Group": "18",
        "Period": 1,
        "Name": "Helium",
        "Mass": 4.003,
        "MeltingPoint": -272.2,
        "BoilingPoint": -268.9,
        "StateRoomTemp": "Gas",
        "Type": "Noble Gas",
    },
    {
        "AtomicNumber": 3,
        "Symbol": "Li",
        "Group": "1",
        "Period": 2,
        "Name": "Lithium",
        "Mass": 6.941,
        "MeltingPoint": 180.5,
        "BoilingPoint": 1342,
        "StateRoomTemp": "Solid",
        "Type": "Alkali Metal",
    },
    {
        "AtomicNumber": 4,
        "Symbol": "Be",
        "Group": "2",
        "Period": 2,
        "Name": "Beryllium",
        "Mass": 9.012,
        "MeltingPoint": 1278,
        "BoilingPoint": 2970,
        "StateRoomTemp": "Solid",
        "Type": "Alkaline Earth",
    },
    {
        "AtomicNumber": 5,
        "Symbol": "B",
        "Group": "13",
        "Period": 2,
        "Name": "Boron",
        "Mass": 10.811,
        "MeltingPoint": 2079,
        "BoilingPoint": 2550,
        "StateRoomTemp": "Solid",
        "Type": "Metalloid",
    },
    {
        "AtomicNumber": 6,
        "Symbol": "C",
        "Group": "14",
        "Period": 2,
        "Name": "Carbon",
        "Mass": 12.011,
        "MeltingPoint": 3367,
        "BoilingPoint": 4827,
        "StateRoomTemp": "Solid",
        "Type": "Nonmetal",
    },
    {
        "AtomicNumber": 7,
        "Symbol": "N",
        "Group": "15",
        "Period": 2,
        "Name": "Nitrogen",
        "Mass": 14.007,
        "MeltingPoint": -209.9,
        "BoilingPoint": -195.8,
        "StateRoomTemp": "Gas",
        "Type": "Nonmetal",
    },
    {
        "AtomicNumber": 8,
        "Symbol": "O",
        "Group": "16",
        "Period": 2,
        "Name": "Oxygen",
        "Mass": 15.999,
        "MeltingPoint": -218.4,
        "BoilingPoint": -183,
        "StateRoomTemp": "Gas",
        "Type": "Nonmetal",
    },
    {
        "AtomicNumber": 9,
        "Symbol": "F",
        "Group": "17",
        "Period": 2,
        "Name": "Fluorine",
        "Mass": 18.998,
        "MeltingPoint": -219.8,
        "BoilingPoint": -188.1,
        "StateRoomTemp": "Gas",
        "Type": "Halogen",
    },
    {
        "AtomicNumber": 10,
        "Symbol": "Ne",
        "Group": "18",
        "Period": 2,
        "Name": "Neon",
        "Mass": 20.18,
        "MeltingPoint": -248.59,
        "BoilingPoint": -246.046,
        "StateRoomTemp": "Gas",
        "Type": "Noble Gas",
    },
    {
        "AtomicNumber": 11,
        "Symbol": "Na",
        "Group": "1",
        "Period": 3,
        "Name": "Sodium",
        "Mass": 22.99,
        "MeltingPoint": 97.8,
        "BoilingPoint": 883,
        "StateRoomTemp": "Solid",
        "Type": "Alkali Metal",
    },
    {
        "AtomicNumber": 12,
        "Symbol": "Mg",
        "Group": "2",
        "Period": 3,
        "Name": "Magnesium",
        "Mass": 24.305,
        "MeltingPoint": 649,
        "BoilingPoint": 1090,
        "StateRoomTemp": "Solid",
        "Type": "Alkaline Earth",
    },
    {
        "AtomicNumber": 13,
        "Symbol": "Al",
        "Group": "13",
        "Period": 3,
        "Name": "Aluminum",
        "Mass": 26.982,
        "MeltingPoint": 660,
        "BoilingPoint": 2467,
        "StateRoomTemp": "Solid",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 14,
        "Symbol": "Si",
        "Group": "14",
        "Period": 3,
        "Name": "Silicon",
        "Mass": 28.085,
        "MeltingPoint": 1410,
        "BoilingPoint": 2355,
        "StateRoomTemp": "Solid",
        "Type": "Metalloid",
    },
    {
        "AtomicNumber": 15,
        "Symbol": "P",
        "Group": "15",
        "Period": 3,
        "Name": "Phosphorus",
        "Mass": 30.974,
        "MeltingPoint": 44.1,
        "BoilingPoint": 280,
        "StateRoomTemp": "Solid",
        "Type": "Nonmetal",
    },
    {
        "AtomicNumber": 16,
        "Symbol": "S",
        "Group": "16",
        "Period": 3,
        "Name": "Sulfur",
        "Mass": 32.066,
        "MeltingPoint": 112.8,
        "BoilingPoint": 444.7,
        "StateRoomTemp": "Solid",
        "Type": "Nonmetal",
    },
    {
        "AtomicNumber": 17,
        "Symbol": "Cl",
        "Group": "17",
        "Period": 3,
        "Name": "Chlorine",
        "Mass": 35.453,
        "MeltingPoint": -101,
        "BoilingPoint": -34.6,
        "StateRoomTemp": "Gas",
        "Type": "Halogen",
    },
    {
        "AtomicNumber": 18,
        "Symbol": "Ar",
        "Group": "18",
        "Period": 3,
        "Name": "Argon",
        "Mass": 39.948,
        "MeltingPoint": -189.2,
        "BoilingPoint": -185.7,
        "StateRoomTemp": "Gas",
        "Type": "Noble Gas",
    },
    {
        "AtomicNumber": 19,
        "Symbol": "K",
        "Group": "1",
        "Period": 4,
        "Name": "Potassium",
        "Mass": 39.098,
        "MeltingPoint": 63.25,
        "BoilingPoint": 760,
        "StateRoomTemp": "Solid",
        "Type": "Alkali Metal",
    },
    {
        "AtomicNumber": 20,
        "Symbol": "Ca",
        "Group": "2",
        "Period": 4,
        "Name": "Calcium",
        "Mass": 40.078,
        "MeltingPoint": 839,
        "BoilingPoint": 1484,
        "StateRoomTemp": "Solid",
        "Type": "Alkaline Earth",
    },
    {
        "AtomicNumber": 21,
        "Symbol": "Sc",
        "Group": "3",
        "Period": 4,
        "Name": "Scandium",
        "Mass": 44.956,
        "MeltingPoint": 1541,
        "BoilingPoint": 2832,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 22,
        "Symbol": "Ti",
        "Group": "4",
        "Period": 4,
        "Name": "Titanium",
        "Mass": 47.862,
        "MeltingPoint": 1660,
        "BoilingPoint": 3287,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 23,
        "Symbol": "V",
        "Group": "5",
        "Period": 4,
        "Name": "Vanadium",
        "Mass": 50.942,
        "MeltingPoint": 1890,
        "BoilingPoint": 3380,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 24,
        "Symbol": "Cr",
        "Group": "6",
        "Period": 4,
        "Name": "Chromium",
        "Mass": 51.996,
        "MeltingPoint": 1857,
        "BoilingPoint": 2672,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 25,
        "Symbol": "Mn",
        "Group": "7",
        "Period": 4,
        "Name": "Manganese",
        "Mass": 54.938,
        "MeltingPoint": 1244,
        "BoilingPoint": 1962,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 26,
        "Symbol": "Fe",
        "Group": "8",
        "Period": 4,
        "Name": "Iron",
        "Mass": 55.845,
        "MeltingPoint": 1535,
        "BoilingPoint": 2750,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 27,
        "Symbol": "Co",
        "Group": "9",
        "Period": 4,
        "Name": "Cobalt",
        "Mass": 58.933,
        "MeltingPoint": 1495,
        "BoilingPoint": 2870,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 28,
        "Symbol": "Ni",
        "Group": "10",
        "Period": 4,
        "Name": "Nickel",
        "Mass": 58.693,
        "MeltingPoint": 1453,
        "BoilingPoint": 2730,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 29,
        "Symbol": "Cu",
        "Group": "11",
        "Period": 4,
        "Name": "Copper",
        "Mass": 63.546,
        "MeltingPoint": 1083,
        "BoilingPoint": 2567,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 30,
        "Symbol": "Zn",
        "Group": "12",
        "Period": 4,
        "Name": "Zinc",
        "Mass": 65.38,
        "MeltingPoint": 419.6,
        "BoilingPoint": 906,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 31,
        "Symbol": "Ga",
        "Group": "13",
        "Period": 4,
        "Name": "Gallium",
        "Mass": 69.723,
        "MeltingPoint": 29.8,
        "BoilingPoint": 2403,
        "StateRoomTemp": "Solid",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 32,
        "Symbol": "Ge",
        "Group": "14",
        "Period": 4,
        "Name": "Germanium",
        "Mass": 72.63,
        "MeltingPoint": 947.4,
        "BoilingPoint": 2830,
        "StateRoomTemp": "Solid",
        "Type": "Metalloid",
    },
    {
        "AtomicNumber": 33,
        "Symbol": "As",
        "Group": "15",
        "Period": 4,
        "Name": "Arsenic",
        "Mass": 74.922,
        "MeltingPoint": 817,
        "BoilingPoint": 617,
        "StateRoomTemp": "Solid",
        "Type": "Metalloid",
    },
    {
        "AtomicNumber": 34,
        "Symbol": "Se",
        "Group": "16",
        "Period": 4,
        "Name": "Selenium",
        "Mass": 78.971,
        "MeltingPoint": 217,
        "BoilingPoint": 685,
        "StateRoomTemp": "Solid",
        "Type": "Nonmetal",
    },
    {
        "AtomicNumber": 35,
        "Symbol": "Br",
        "Group": "17",
        "Period": 4,
        "Name": "Bromine",
        "Mass": 79.904,
        "MeltingPoint": -7.2,
        "BoilingPoint": 58.8,
        "StateRoomTemp": "Liquid",
        "Type": "Halogen",
    },
    {
        "AtomicNumber": 36,
        "Symbol": "Kr",
        "Group": "18",
        "Period": 4,
        "Name": "Krypton",
        "Mass": 83.798,
        "MeltingPoint": -157,
        "BoilingPoint": -152,
        "StateRoomTemp": "Gas",
        "Type": "Noble Gas",
    },
    {
        "AtomicNumber": 37,
        "Symbol": "Rb",
        "Group": "1",
        "Period": 5,
        "Name": "Rubidium",
        "Mass": 85.467,
        "MeltingPoint": 38.9,
        "BoilingPoint": 686,
        "StateRoomTemp": "Solid",
        "Type": "Alkali Metal",
    },
    {
        "AtomicNumber": 38,
        "Symbol": "Sr",
        "Group": "2",
        "Period": 5,
        "Name": "Strontium",
        "Mass": 87.62,
        "MeltingPoint": 769,
        "BoilingPoint": 1384,
        "StateRoomTemp": "Solid",
        "Type": "Alkaline Earth",
    },
    {
        "AtomicNumber": 39,
        "Symbol": "Y",
        "Group": "3",
        "Period": 5,
        "Name": "Yttrium",
        "Mass": 88.906,
        "MeltingPoint": 1523,
        "BoilingPoint": 3337,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 40,
        "Symbol": "Zr",
        "Group": "4",
        "Period": 5,
        "Name": "Zirconium",
        "Mass": 91.224,
        "MeltingPoint": 1852,
        "BoilingPoint": 4377,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 41,
        "Symbol": "Nb",
        "Group": "5",
        "Period": 5,
        "Name": "Niobium",
        "Mass": 92.906,
        "MeltingPoint": 2468,
        "BoilingPoint": 4742,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 42,
        "Symbol": "Mo",
        "Group": "6",
        "Period": 5,
        "Name": "Molybdenum",
        "Mass": 95.95,
        "MeltingPoint": 2617,
        "BoilingPoint": 4612,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 43,
        "Symbol": "Tc",
        "Group": "7",
        "Period": 5,
        "Name": "Technetium",
        "Mass": 96.906,
        "MeltingPoint": 2172,
        "BoilingPoint": 4877,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 44,
        "Symbol": "Ru",
        "Group": "8",
        "Period": 5,
        "Name": "Ruthenium",
        "Mass": 101.07,
        "MeltingPoint": 2310,
        "BoilingPoint": 3900,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 45,
        "Symbol": "Rh",
        "Group": "9",
        "Period": 5,
        "Name": "Rhodium",
        "Mass": 102.9,
        "MeltingPoint": 1966,
        "BoilingPoint": 3727,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 46,
        "Symbol": "Pd",
        "Group": "10",
        "Period": 5,
        "Name": "Palladium",
        "Mass": 106.42,
        "MeltingPoint": 1554,
        "BoilingPoint": 3140,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 47,
        "Symbol": "Ag",
        "Group": "11",
        "Period": 5,
        "Name": "Silver",
        "Mass": 107.87,
        "MeltingPoint": 962,
        "BoilingPoint": 2212,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 48,
        "Symbol": "Cd",
        "Group": "12",
        "Period": 5,
        "Name": "Cadmium",
        "Mass": 112.41,
        "MeltingPoint": 320.9,
        "BoilingPoint": 765,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 49,
        "Symbol": "In",
        "Group": "13",
        "Period": 5,
        "Name": "Indium",
        "Mass": 114.82,
        "MeltingPoint": 156.6,
        "BoilingPoint": 2080,
        "StateRoomTemp": "Solid",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 50,
        "Symbol": "Sn",
        "Group": "14",
        "Period": 5,
        "Name": "Tin",
        "Mass": 118.71,
        "MeltingPoint": 232,
        "BoilingPoint": 2270,
        "StateRoomTemp": "Solid",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 51,
        "Symbol": "Sb",
        "Group": "15",
        "Period": 5,
        "Name": "Antimony",
        "Mass": 121.76,
        "MeltingPoint": 631,
        "BoilingPoint": 1950,
        "StateRoomTemp": "Solid",
        "Type": "Metalloid",
    },
    {
        "AtomicNumber": 52,
        "Symbol": "Te",
        "Group": "16",
        "Period": 5,
        "Name": "Tellurium",
        "Mass": 127.6,
        "MeltingPoint": 449.5,
        "BoilingPoint": 989.8,
        "StateRoomTemp": "Solid",
        "Type": "Metalloid",
    },
    {
        "AtomicNumber": 53,
        "Symbol": "I",
        "Group": "17",
        "Period": 5,
        "Name": "Iodine",
        "Mass": 126.9,
        "MeltingPoint": 113.5,
        "BoilingPoint": 184,
        "StateRoomTemp": "Solid",
        "Type": "Halogen",
    },
    {
        "AtomicNumber": 54,
        "Symbol": "Xe",
        "Group": "18",
        "Period": 5,
        "Name": "Xenon",
        "Mass": 131.293,
        "MeltingPoint": -111.8,
        "BoilingPoint": -107.1,
        "StateRoomTemp": "Gas",
        "Type": "Noble Gas",
    },
    {
        "AtomicNumber": 55,
        "Symbol": "Cs",
        "Group": "1",
        "Period": 6,
        "Name": "Cesium",
        "Mass": 132.91,
        "MeltingPoint": 28.4,
        "BoilingPoint": 669,
        "StateRoomTemp": "Solid",
        "Type": "Alkali Metal",
    },
    {
        "AtomicNumber": 56,
        "Symbol": "Ba",
        "Group": "2",
        "Period": 6,
        "Name": "Barium",
        "Mass": 137.33,
        "MeltingPoint": 725,
        "BoilingPoint": 1640,
        "StateRoomTemp": "Solid",
        "Type": "Alkaline Earth",
    },
    {
        "AtomicNumber": 57,
        "Symbol": "La",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Lanthanum",
        "Mass": 138.91,
        "MeltingPoint": 920,
        "BoilingPoint": 3454,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 58,
        "Symbol": "Ce",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Cerium",
        "Mass": 140.12,
        "MeltingPoint": 798,
        "BoilingPoint": 3257,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 59,
        "Symbol": "Pr",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Praseodymium",
        "Mass": 140.91,
        "MeltingPoint": 931,
        "BoilingPoint": 3017,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 60,
        "Symbol": "Nd",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Neodymium",
        "Mass": 144.24,
        "MeltingPoint": 1016,
        "BoilingPoint": 3127,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 61,
        "Symbol": "Pm",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Promethium",
        "Mass": 145,
        "MeltingPoint": 1042,
        "BoilingPoint": 3000,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 62,
        "Symbol": "Sm",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Samarium",
        "Mass": 150.36,
        "MeltingPoint": 1074,
        "BoilingPoint": 1794,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 63,
        "Symbol": "Eu",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Europium",
        "Mass": 151.96,
        "MeltingPoint": 822,
        "BoilingPoint": 1529,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 64,
        "Symbol": "Gd",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Gadolinium",
        "Mass": 157.25,
        "MeltingPoint": 1313,
        "BoilingPoint": 3273,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 65,
        "Symbol": "Tb",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Terbium",
        "Mass": 158.92,
        "MeltingPoint": 1365,
        "BoilingPoint": 3230,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 66,
        "Symbol": "Dy",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Dysprosium",
        "Mass": 162.5,
        "MeltingPoint": 1412,
        "BoilingPoint": 2567,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 67,
        "Symbol": "Ho",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Holmium",
        "Mass": 164.93,
        "MeltingPoint": 1474,
        "BoilingPoint": 2700,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 68,
        "Symbol": "Er",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Erbium",
        "Mass": 167.26,
        "MeltingPoint": 1529,
        "BoilingPoint": 2868,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 69,
        "Symbol": "Tm",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Thulium",
        "Mass": 168.93,
        "MeltingPoint": 1545,
        "BoilingPoint": 1950,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 70,
        "Symbol": "Yb",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Ytterbium",
        "Mass": 173.05,
        "MeltingPoint": 819,
        "BoilingPoint": 1196,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 71,
        "Symbol": "Lu",
        "Group": "Lanthanoids",
        "Period": 6,
        "Name": "Lutetium",
        "Mass": 174.97,
        "MeltingPoint": 1663,
        "BoilingPoint": 3402,
        "StateRoomTemp": "Solid",
        "Type": "Lanthanoid",
    },
    {
        "AtomicNumber": 72,
        "Symbol": "Hf",
        "Group": "4",
        "Period": 6,
        "Name": "Hafnium",
        "Mass": 178.49,
        "MeltingPoint": 2227,
        "BoilingPoint": 4600,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 73,
        "Symbol": "Ta",
        "Group": "5",
        "Period": 6,
        "Name": "Tantalum",
        "Mass": 180.94,
        "MeltingPoint": 2996,
        "BoilingPoint": 5425,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 74,
        "Symbol": "W",
        "Group": "6",
        "Period": 6,
        "Name": "Tungsten",
        "Mass": 183.84,
        "MeltingPoint": 3410,
        "BoilingPoint": 5660,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 75,
        "Symbol": "Re",
        "Group": "7",
        "Period": 6,
        "Name": "Rhenium",
        "Mass": 186.21,
        "MeltingPoint": 3180,
        "BoilingPoint": 5600,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 76,
        "Symbol": "Os",
        "Group": "8",
        "Period": 6,
        "Name": "Osmium",
        "Mass": 190.23,
        "MeltingPoint": 3045,
        "BoilingPoint": 5030,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 77,
        "Symbol": "Ir",
        "Group": "9",
        "Period": 6,
        "Name": "Iridium",
        "Mass": 192.22,
        "MeltingPoint": 2410,
        "BoilingPoint": 4130,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 78,
        "Symbol": "Pt",
        "Group": "10",
        "Period": 6,
        "Name": "Platinum",
        "Mass": 195.08,
        "MeltingPoint": 1772,
        "BoilingPoint": 3827,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 79,
        "Symbol": "Au",
        "Group": "11",
        "Period": 6,
        "Name": "Gold",
        "Mass": 196.97,
        "MeltingPoint": 1064,
        "BoilingPoint": 3080,
        "StateRoomTemp": "Solid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 80,
        "Symbol": "Hg",
        "Group": "12",
        "Period": 6,
        "Name": "Mercury",
        "Mass": 200.59,
        "MeltingPoint": -38.9,
        "BoilingPoint": 357,
        "StateRoomTemp": "Liquid",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 81,
        "Symbol": "Tl",
        "Group": "13",
        "Period": 6,
        "Name": "Thallium",
        "Mass": 204.38,
        "MeltingPoint": 303,
        "BoilingPoint": 1457,
        "StateRoomTemp": "Solid",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 82,
        "Symbol": "Pb",
        "Group": "14",
        "Period": 6,
        "Name": "Lead",
        "Mass": 207.2,
        "MeltingPoint": 327.5,
        "BoilingPoint": 1740,
        "StateRoomTemp": "Solid",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 83,
        "Symbol": "Bi",
        "Group": "15",
        "Period": 6,
        "Name": "Bismuth",
        "Mass": 208.98,
        "MeltingPoint": 271,
        "BoilingPoint": 1560,
        "StateRoomTemp": "Solid",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 84,
        "Symbol": "Po",
        "Group": "16",
        "Period": 6,
        "Name": "Polonium",
        "Mass": 209,
        "MeltingPoint": 254,
        "BoilingPoint": 962,
        "StateRoomTemp": "Solid",
        "Type": "Metalloid",
    },
    {
        "AtomicNumber": 85,
        "Symbol": "At",
        "Group": "17",
        "Period": 6,
        "Name": "Astatine",
        "Mass": 210,
        "MeltingPoint": 302,
        "BoilingPoint": 337,
        "StateRoomTemp": "Solid",
        "Type": "Halogen",
    },
    {
        "AtomicNumber": 86,
        "Symbol": "Rn",
        "Group": "18",
        "Period": 6,
        "Name": "Radon",
        "Mass": 222,
        "MeltingPoint": -71,
        "BoilingPoint": -61.8,
        "StateRoomTemp": "Gas",
        "Type": "Noble Gas",
    },
    {
        "AtomicNumber": 87,
        "Symbol": "Fr",
        "Group": "1",
        "Period": 7,
        "Name": "Francium",
        "Mass": 223,
        "MeltingPoint": 27,
        "BoilingPoint": 677,
        "StateRoomTemp": "Solid",
        "Type": "Alkali Metal",
    },
    {
        "AtomicNumber": 88,
        "Symbol": "Ra",
        "Group": "2",
        "Period": 7,
        "Name": "Radium",
        "Mass": 226,
        "MeltingPoint": 700,
        "BoilingPoint": 1140,
        "StateRoomTemp": "Solid",
        "Type": "Alkaline Earth",
    },
    {
        "AtomicNumber": 89,
        "Symbol": "Ac",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Actinium",
        "Mass": 227,
        "MeltingPoint": 1050,
        "BoilingPoint": 3200,
        "StateRoomTemp": "Solid",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 90,
        "Symbol": "Th",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Thorium",
        "Mass": 232.04,
        "MeltingPoint": 1750,
        "BoilingPoint": 4790,
        "StateRoomTemp": "Solid",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 91,
        "Symbol": "Pa",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Protactinium",
        "Mass": 231.04,
        "MeltingPoint": 1570,
        "BoilingPoint": 4000,
        "StateRoomTemp": "Solid",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 92,
        "Symbol": "U",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Uranium",
        "Mass": 238.03,
        "MeltingPoint": 1132,
        "BoilingPoint": 3818,
        "StateRoomTemp": "Solid",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 93,
        "Symbol": "Np",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Neptunium",
        "Mass": 237.05,
        "MeltingPoint": 640,
        "BoilingPoint": 3900,
        "StateRoomTemp": "Solid",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 94,
        "Symbol": "Pu",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Plutonium",
        "Mass": 244.06,
        "MeltingPoint": 641,
        "BoilingPoint": 3232,
        "StateRoomTemp": "Solid",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 95,
        "Symbol": "Am",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Americium",
        "Mass": 243.06,
        "MeltingPoint": 994,
        "BoilingPoint": 2607,
        "StateRoomTemp": "Solid",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 96,
        "Symbol": "Cm",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Curium",
        "Mass": 247.07,
        "MeltingPoint": 1340,
        "BoilingPoint": None,
        "StateRoomTemp": "Solid",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 97,
        "Symbol": "Bk",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Berkelium",
        "Mass": 247.07,
        "MeltingPoint": 986,
        "BoilingPoint": None,
        "StateRoomTemp": "Solid",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 98,
        "Symbol": "Cf",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Californium",
        "Mass": 251.08,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 99,
        "Symbol": "Es",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Einsteinium",
        "Mass": 252.08,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 100,
        "Symbol": "Fm",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Fermium",
        "Mass": 257.1,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 101,
        "Symbol": "Md",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Mendelevium",
        "Mass": 258.1,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 102,
        "Symbol": "No",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Nobelium",
        "Mass": 259.1,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 103,
        "Symbol": "Lr",
        "Group": "Actinoids",
        "Period": 7,
        "Name": "Lawrencium",
        "Mass": 262.11,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Actinoid",
    },
    {
        "AtomicNumber": 104,
        "Symbol": "Rf",
        "Group": "4",
        "Period": 7,
        "Name": "Rutherfordium",
        "Mass": 267.12,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 105,
        "Symbol": "Db",
        "Group": "5",
        "Period": 7,
        "Name": "Dubnium",
        "Mass": 270.13,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 106,
        "Symbol": "Sg",
        "Group": "6",
        "Period": 7,
        "Name": "Seaborgium",
        "Mass": 269.13,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 107,
        "Symbol": "Bh",
        "Group": "7",
        "Period": 7,
        "Name": "Bohrium",
        "Mass": 270.13,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 108,
        "Symbol": "Hs",
        "Group": "8",
        "Period": 7,
        "Name": "Hassium",
        "Mass": 269.13,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 109,
        "Symbol": "Mt",
        "Group": "9",
        "Period": 7,
        "Name": "Meitnerium",
        "Mass": 278.16,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 110,
        "Symbol": "Ds",
        "Group": "10",
        "Period": 7,
        "Name": "Darmstadtium",
        "Mass": 281.17,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 111,
        "Symbol": "Rg",
        "Group": "11",
        "Period": 7,
        "Name": "Roentgenium",
        "Mass": 281.17,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 112,
        "Symbol": "Cn",
        "Group": "12",
        "Period": 7,
        "Name": "Copernicium",
        "Mass": 285.18,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Transition Metal",
    },
    {
        "AtomicNumber": 113,
        "Symbol": "Nh",
        "Group": "13",
        "Period": 7,
        "Name": "Nihonium",
        "Mass": 286.18,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 114,
        "Symbol": "Fl",
        "Group": "14",
        "Period": 7,
        "Name": "Flerovium",
        "Mass": 289.19,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 115,
        "Symbol": "Mc",
        "Group": "15",
        "Period": 7,
        "Name": "Moscovium",
        "Mass": 289.2,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 116,
        "Symbol": "Lv",
        "Group": "16",
        "Period": 7,
        "Name": "Livermorium",
        "Mass": 293.2,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Basic Metal",
    },
    {
        "AtomicNumber": 117,
        "Symbol": "Ts",
        "Group": "17",
        "Period": 7,
        "Name": "Tennessine",
        "Mass": 293.21,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Halogen",
    },
    {
        "AtomicNumber": 118,
        "Symbol": "Og",
        "Group": "18",
        "Period": 7,
        "Name": "Oganesson",
        "Mass": 294.21,
        "MeltingPoint": None,
        "BoilingPoint": None,
        "StateRoomTemp": "",
        "Type": "Noble Gas",
    },
]

def table_position(element):
    """Return the element's zero-based column and row in the overview."""
    number = element["AtomicNumber"]

    # Detached rows start under column 3.
    if number >= 57 and number <= 71:
        return (number - 57 + 2, 8)

    if number >= 89 and number <= 103:
        return (number - 89 + 2, 9)

    return (int(element["Group"]) - 1, element["Period"] - 1)

def table_hold(frame, milliseconds, delay):
    """Hold a stationary frame using the Root's frame delay."""
    count = max(1, int(math.round(milliseconds / float(delay))))
    return render.Animation(
        children = [frame for unused in range(count)],
    )

def table_mix(start, end, progress):
    """Interpolate and snap to the nearest display pixel."""
    return int(math.round(start + (end - start) * progress))

def table_rectangle(x, y, width, height, color, screen_width, screen_height):
    """Draw a rectangle clipped to the screen.

    Clipping here keeps all Padding values nonnegative, including
    when the zoom moves most of the table offscreen.
    """
    left = max(0, x)
    top = max(0, y)
    right = min(screen_width, x + width)
    bottom = min(screen_height, y + height)

    if right <= left or bottom <= top:
        return None

    return render.Padding(
        pad = (left, top, 0, 0),
        child = render.Box(
            width = right - left,
            height = bottom - top,
            color = color,
        ),
    )

def table_add_rectangle(
        children,
        x,
        y,
        width,
        height,
        color,
        screen_width,
        screen_height):
    rectangle = table_rectangle(
        x,
        y,
        width,
        height,
        color,
        screen_width,
        screen_height,
    )
    if rectangle != None:
        children.append(rectangle)

def table_frame(
        selected,
        progress,
        highlight,
        dim_others,
        tile_width,
        tile_height,
        tile_y):
    """Render an overview or one zoom frame.

    progress=0: full table.
    progress=1: selected cell occupies the detail tile's bounds.
    """
    screen_width = canvas.width()
    screen_height = canvas.height()

    # Integer enlargement on a 128x64 display; native size on 64x32.
    unit = max(1, min(screen_width // 64, screen_height // 32))

    cell = 2 * unit
    pitch = 3 * unit

    map_width = 53 * unit
    map_height = 29 * unit

    origin_x = (screen_width - map_width) // 2
    origin_y = (screen_height - map_height) // 2

    selected_col, selected_row = table_position(selected)
    selected_x = origin_x + selected_col * pitch
    selected_y = origin_y + selected_row * pitch

    # Enlarge the map around the selected element while moving that
    # element into the exact bounds reserved for the detail tile.
    scale_x = 1.0 + (tile_width / float(cell) - 1.0) * progress
    scale_y = 1.0 + (tile_height / float(cell) - 1.0) * progress

    anchor_x = table_mix(selected_x, 0, progress)
    anchor_y = table_mix(selected_y, tile_y, progress)

    children = [
        render.Box(
            width = screen_width,
            height = screen_height,
            color = "#000000",
        ),
    ]

    # Include dim main-table placeholders for the detached series.
    cells = [
        (2, 5, "#303030", False),
        (2, 6, "#303030", False),
    ]

    for element in ELEMENTS:
        col, row = table_position(element)
        active = element["AtomicNumber"] == selected["AtomicNumber"]

        color = CATEGORY_COLORS[element["Type"]]
        if not color.startswith("#"):
            color = "#" + color

        if dim_others and not active:
            color = "#202020"

        if active and highlight:
            color = "#ffffff"

        cells.append((col, row, color, active))

    # Draw the selected cell last so it remains clearly visible.
    for active_pass in [False, True]:
        for col, row, color, active in cells:
            if active != active_pass:
                continue

            x = anchor_x + int(round(
                (col - selected_col) * pitch * scale_x,
            ))
            y = anchor_y + int(round(
                (row - selected_row) * pitch * scale_y,
            ))

            width = max(1, int(round(cell * scale_x)))
            height = max(1, int(round(cell * scale_y)))

            table_add_rectangle(
                children,
                x,
                y,
                width,
                height,
                color,
                screen_width,
                screen_height,
            )

            # As the selected cell expands, turn it into a border.
            # The existing detailed tile replaces it after the zoom.
            if active and progress > 0 and width > 4 and height > 4:
                border = unit

                table_add_rectangle(
                    children,
                    x + border,
                    y + border,
                    width - 2 * border,
                    height - 2 * border,
                    "#000000",
                    screen_width,
                    screen_height,
                )

    return render.Stack(children = children)

def build_table_intro(
        selected,
        delay,
        tile_width,
        tile_height,
        tile_y):
    """Overview -> blinking location -> zoom -> brief landing hold."""
    overview = table_frame(
        selected,
        0.0,
        False,
        False,
        tile_width,
        tile_height,
        tile_y,
    )

    highlighted = table_frame(
        selected,
        0.0,
        True,
        True,
        tile_width,
        tile_height,
        tile_y,
    )

    normal_selected = table_frame(
        selected,
        0.0,
        False,
        True,
        tile_width,
        tile_height,
        tile_y,
    )

    stages = [
        table_hold(overview, 1000, delay),
    ]

    for _ in range(3):
        stages.append(table_hold(highlighted, 180, delay))
        stages.append(table_hold(normal_selected, 180, delay))

    zoom_frames = []
    zoom_steps = max(2, int(round(1400 / float(delay))))

    for step in range(zoom_steps + 1):
        t = step / float(zoom_steps)

        # Smoothstep: accelerate gently, then ease into the landing.
        progress = t * t * (3.0 - 2.0 * t)

        zoom_frames.append(
            table_frame(
                selected,
                progress,
                False,
                True,
                tile_width,
                tile_height,
                tile_y,
            ),
        )

    stages.append(render.Animation(children = zoom_frames))
    stages.append(table_hold(zoom_frames[-1], 150, delay))

    return render.Sequence(children = stages)

def get_main_commentary(element):
    """Describe the element's place in the periodic table."""
    group = element["Group"]
    if group in ["Lanthanoids", "Actinoids"]:
        return "Atomic number {}, {} belongs to the {} in period {}.".format(
            element["AtomicNumber"],
            element["Name"],
            group.lower(),
            element["Period"],
        )
    return "Atomic number {}, {} is in group {} and period {}.".format(
        element["AtomicNumber"],
        element["Name"],
        group,
        element["Period"],
    )

def get_secondary_commentary(element):
    """Describe classification and neutral-atom particle counts."""
    element_type = element["Type"].lower()
    article = "an" if element_type[0] in "aeiou" else "a"

    # Neutron counts require an identified isotope, not the Mass field.
    return "{} is {} {}. A neutral atom has {} protons and {} electrons.".format(
        element["Name"],
        article,
        element_type,
        element["AtomicNumber"],
        element["AtomicNumber"],
    )

def get_tertiary_commentary(element):
    """Describe available physical properties without discarding zero values."""
    parts = []
    if element["StateRoomTemp"]:
        parts.append("{} is {} at room temperature.".format(
            element["Name"],
            element["StateRoomTemp"].lower(),
        ))
    if element["MeltingPoint"] != None:
        parts.append("Melting point: {}{}C.".format(element["MeltingPoint"], chr(176)))
    if element["BoilingPoint"] != None:
        parts.append("Boiling point: {}{}C.".format(element["BoilingPoint"], chr(176)))
    return " ".join(parts) if parts else "Physical-property data unavailable."

def day_of_year(date):
    """Return calendar day 1-366; date must already be in the target timezone."""
    days_before_month = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
    leap_year = date.year % 4 == 0 and (date.year % 100 != 0 or date.year % 400 == 0)
    result = days_before_month[date.month - 1] + date.day
    if leap_year and date.month > 2:
        result += 1
    return result

def main(config):
    """Display one element, with commentary rows scrolling in sequence."""

    is_double_sized = canvas.is2x()
    screen_width = canvas.width()

    show_intro = config.bool("show_intro", True)

    if is_double_sized:
        small_font = "5x8"
        large_font = "terminus-16"
        box_width = 53
        spacer_size = 4
        adjustment = 1
        commentary_line_height = 16
    else:
        small_font = "CG-pixel-3x5-mono"
        large_font = "5x8"
        box_width = 32
        spacer_size = 2
        adjustment = 0
        commentary_line_height = 8

    # Resolve the timestamp once, including an optional testing override.
    configured_time = config.get("time")
    now = time.parse_time(configured_time) if configured_time else time.now()
    now = now.in_location(DEFAULT_TIMEZONE)

    # January 1 always starts with hydrogen.
    display_mode = config.get(
        "display",
        ELEMENT_DISPLAY_OPTIONS[0].value,
    )

    if display_mode == "Random":
        random.seed(now.unix // 60)
        current_element = ELEMENTS[int(random.number(0, len(ELEMENTS)))]
    else:
        current_element = ELEMENTS[(day_of_year(now) - 1) % len(ELEMENTS)]

    element_color = CATEGORY_COLORS[current_element["Type"]]

    commentary_texts = [
        current_element["Name"],
        get_main_commentary(current_element),
        get_secondary_commentary(current_element),
        get_tertiary_commentary(current_element),
    ]

    # Root delay is milliseconds per frame.
    delay = int(
        config.get("scroll", SCROLL_SPEED_OPTIONS[0].value),
    )
    if is_double_sized:
        delay = max(1, delay // 2)
    else:
        delay = max(1, delay)

    commentary_width = screen_width - box_width - 3

    # Pause for two seconds before reading each row.
    # Adjust this value to change the pause between active rows.
    reading_pause_ms = 200
    reading_pause_frames = max(1, reading_pause_ms // delay)

    # Stationary previews of all four rows.
    # A one-line-high WrappedText clips the remaining text instead
    # of allowing it to run into adjacent rows.
    static_rows = []

    for text in commentary_texts:
        static_rows.append(
            render.WrappedText(
                content = text,
                width = commentary_width,
                height = commentary_line_height,
                font = large_font,
                color = "#606060",
                align = "left",
            ),
        )

    static_commentary = render.Column(
        children = static_rows,
        main_align = "start",
        cross_align = "start",
    )

    # Each stage contains only ONE animated commentary row.
    # Sequence completes that stage before starting the next.
    commentary_stages = []

    for active_index in range(len(commentary_texts)):
        # Hold the stationary previews before this row scrolls.
        commentary_stages.append(
            render.Animation(
                children = [
                    static_commentary
                    for unused in range(reading_pause_frames)
                ],
            ),
        )

        stage_rows = []

        for row_index in range(len(commentary_texts)):
            if row_index == active_index:
                stage_rows.append(
                    render.Marquee(
                        width = commentary_width,
                        child = render.Text(
                            commentary_texts[row_index],
                            color = "#ffd700",
                            font = large_font,
                            height = commentary_line_height,
                        ),
                    ),
                )
            else:
                stage_rows.append(static_rows[row_index])

        commentary_stages.append(
            render.Column(
                children = stage_rows,
                main_align = "start",
                cross_align = "start",
            ),
        )

    commentary = render.Sequence(
        children = commentary_stages,
    )

    # Left-hand periodic-table tile.

    commentary = render.Sequence(
        children = commentary_stages,
    )

    element_tile = render.Row(
        children = [
            render.Box(
                width = 1,
                height = box_width,
                color = element_color,
            ),
            render.Column(
                children = [
                    render.Box(
                        width = box_width,
                        height = 1,
                        color = element_color,
                    ),
                    render.Box(
                        width = box_width,
                        height = spacer_size,
                        color = "#000000",
                    ),
                    render.Text(
                        " {}".format(current_element["AtomicNumber"]),
                        color = "#ffffff",
                        font = small_font,
                    ),
                    render.Box(
                        width = box_width,
                        height = spacer_size,
                        color = "#000000",
                    ),
                    render.Text(
                        " {}".format(current_element["Symbol"]),
                        color = "#ffffff",
                        font = small_font,
                    ),
                    render.Box(
                        width = box_width,
                        height = spacer_size,
                        color = "#000000",
                    ),
                    render.Marquee(
                        width = box_width - 2,
                        child = render.Text(
                            " {}".format(current_element["Name"]),
                            color = "#ffffff",
                            font = small_font,
                        ),
                    ),
                    render.Box(
                        width = box_width,
                        height = spacer_size,
                        color = "#000000",
                    ),
                    render.Marquee(
                        width = box_width - 2,
                        child = render.Text(
                            " {}".format(current_element["Mass"]),
                            color = "#ffffff",
                            font = small_font,
                        ),
                    ),
                    render.Box(
                        width = box_width,
                        height = spacer_size - adjustment,
                        color = "#000000",
                    ),
                    render.Box(
                        width = box_width,
                        height = 1,
                        color = element_color,
                    ),
                ],
            ),
            render.Box(
                width = 1,
                height = box_width,
                color = element_color,
            ),
        ],
    )

    # Existing detail screen, unchanged in content.
    details = center_on_square(
        render.Row(
            children = [
                element_tile,
                render.Box(
                    width = 1,
                    height = box_width,
                    color = "#000000",
                ),
                commentary,
            ],
            cross_align = "start",
        ),
    )

    # The tile includes a one-pixel border on each side.
    tile_width = box_width + 2
    tile_height = box_width

    # On the square display, center_on_square() centers the detail
    # scene vertically. Match that landing position for the zoom.
    scene_height = max(
        tile_height,
        len(commentary_texts) * commentary_line_height,
    )
    tile_y = (
        max(0, (canvas.height() - scene_height) // 2) if is_square() else 0
    )

    sequence_children = [details]

    if show_intro:
        intro = build_table_intro(
            selected = current_element,
            delay = delay,
            tile_width = tile_width,
            tile_height = tile_height,
            tile_y = tile_y,
        )
        sequence_children = [intro, details]

    return render.Root(
        child = render.Sequence(children = sequence_children),
        show_full_animation = True,
        delay = delay,
    )

SCROLL_SPEED_OPTIONS = [
    schema.Option(
        display = "Slow Scroll",
        value = "60",
    ),
    schema.Option(
        display = "Medium Scroll",
        value = "45",
    ),
    schema.Option(
        display = "Fast Scroll",
        value = "30",
    ),
]

ELEMENT_DISPLAY_OPTIONS = [
    schema.Option(
        display = "One Element Per Day",
        value = "OncePerDay",
    ),
    schema.Option(
        display = "Random Element Each Minute",
        value = "Random",
    ),
]

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Toggle(
                id = "show_intro",
                name = "Table Intro",
                desc = "Start with a zoom from the full periodic table",
                icon = "magnifyingGlassPlus",
                default = True,
            ),
            schema.Dropdown(
                id = "scroll",
                name = "Scroll",
                desc = "Scroll Speed",
                icon = "stopwatch",
                options = SCROLL_SPEED_OPTIONS,
                default = SCROLL_SPEED_OPTIONS[0].value,
            ),
            schema.Dropdown(
                id = "display",
                name = "Display",
                desc = "Display Choice",
                icon = "display",
                options = ELEMENT_DISPLAY_OPTIONS,
                default = ELEMENT_DISPLAY_OPTIONS[0].value,
            ),
        ],
    )
