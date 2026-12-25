from typing import NamedTuple


class Line(NamedTuple):
    text: str
    bubble: str
    hint: str = ""
    clue: bool = False  # Announce the hint once in the event feed.


# Lines per NPC and story stage. A stage without its own line falls back to the
# next one listed by CellBlockSession.story_stages().
DIALOGUE = {
    "left_inner": {
        "cells": Line(
            "Lockdown sweep tonight. The West Officer walks a loop past our doors. "
            "Wait for the boots to move away, then go, and stay low.",
            "Sweep tonight. Wait for the boots to pass.",
            "Crouch (Q) so guards need to be closer to spot you",
        ),
        "wire": Line(
            "Maintenance dropped a coil of Copper Wire by the south wall, just west of the laundry cart. "
            "The West Officer passes right over it, so grab it when they turn the corner.",
            "Copper Wire. South wall, by the laundry cart.",
            "Copper Wire is on the south wall of the West Gallery, near the Laundry Cart",
            True,
        ),
        "code": Line(
            "Hear that hum? The East Panel has power again. Those marks on your arm are the code, "
            "and the order matters.",
            "Panel's humming. Check your tattoo.",
            "Read the tattoo (M), then signal all 3 symbols in order",
        ),
        "gate": Line(
            "Both gallery gates are open! The courtyard bolt is too heavy for one person. Pull it together.",
            "Gates are open. Pull that bolt together!",
            "Both hold E at the Courtyard Gate",
        ),
        "escape": Line(
            "The sweep is over, so walk easy. The corner of the Navigator's cell sounds hollow. "
            "Someone with a Metal Spoon could dig there.",
            "That cell corner sounds hollow...",
            "Bring the Metal Spoon to the Navigator's cell to dig a tunnel",
            True,
        ),
        "tunnel": Line(
            "I can hear you digging through the wall. Go slow, and throw the rug over it when boots come by.",
            "Cover that hole when boots come by.",
            "Q+E digs quietly · T covers the tunnel",
        ),
    },
    "left_outer": {
        "cells": Line(
            "Keep your voice down. Shouting (V) near an officer brings them straight to you. "
            "The two wings talk with their hands, through the central bars.",
            "Don't shout. Use your hands.",
            "Signal with C, then 1 / 2 / 3, at the central bars",
            True,
        ),
        "wire": Line(
            "Officer in your way? Shove the Laundry Cart. They will come to check the racket, "
            "and you slip around the other side. And no shouting (V): use your hands (C) at the central bars.",
            "Shove the laundry cart. They'll come running.",
            "E at the Laundry Cart pulls the West Officer away · signal with C at the bars",
            True,
        ),
        "code": Line(
            "Your partner can't see your hands from the panel. Make them come to the bars, "
            "then show one symbol at a time.",
            "They have to come to the bars to see you.",
            "Hand signals need a clear view within about 5 tiles",
        ),
        "gate": Line(
            "Corridor is clear. Meet them in the middle and stop whispering to me!",
            "Corridor's clear. Go!",
            "Meet at the Courtyard Gate",
        ),
        "escape": Line(
            "Out there it is the same rule: hands before voices. And shelves hide you better than luck does.",
            "Hands before voices. Always.",
            "Guards hear your voice chat",
        ),
    },
    "right_inner": {
        "wire": Line(
            "The East Panel wiring is severed. Copper from the West side would fix it, and small things "
            "fit through the slot in the central bars.",
            "Panel's dead. Pass copper through the bars.",
            "The panel needs Copper Wire · small items fit through the central bars",
            True,
        ),
        "code": Line(
            "Nice wiring. Now it wants three symbols in order. Get one wrong and it buzzes "
            "loud enough to bring the East Officer.",
            "Three symbols. A wrong one buzzes loud.",
            "Read your partner's signals at the bars, then enter all 3",
        ),
        "gate": Line(
            "You did it, the gates are open. The lower corridor leads to the courtyard.",
            "Gates are open. Head down!",
            "Meet your partner in the lower corridor",
        ),
        "escape": Line(
            "They never fixed that panel properly. If the power station goes down too, "
            "every camera in this place goes blind.",
            "Cut the power and the cameras go blind.",
            "Sabotage the Power Station in Maintenance for a 25s blackout",
            True,
        ),
    },
    "right_outer": {
        "cells": Line(
            "Work that lock with your clip. Two pins. Lift slowly, let go when it feels right, "
            "and only while the East Officer is far off. A slip rattles the whole door.",
            "Two pins. Lift slow, release in the green.",
            "Hold E to lift a pin, release it in the green zone",
            True,
        ),
        "wire": Line(
            "Wait for the East Officer to turn before you move. Your false pocket hides one small thing "
            "from their eyes, but never from a frisk.",
            "Wait for the officer to turn around.",
            "Your false pocket hides 1 small item from sight, not from frisks",
            True,
        ),
        "code": Line(
            "Watch your partner's hands at the bars and remember the order. Then back to the panel "
            "while the officer walks the far side.",
            "Remember the order. Then back to the panel.",
            "All 3 symbols must be signalled before they work",
        ),
        "gate": Line(
            "Go on, your partner will be waiting downstairs. That bolt needs four hands.",
            "That bolt needs four hands.",
            "Both hold E at the Courtyard Gate",
        ),
        "escape": Line(
            "Picked your own cell open, eh? The library shortcut has a nastier lock. "
            "Three pins, and it needs the Service Key.",
            "Nice lockwork. Try the library next.",
            "The Service Key is kept in Security",
        ),
    },
    "brawler_bruno": {
        "escape": Line(
            "Rico owes me a dessert. I would settle it right here, but not for free. "
            "Win a favor at the Yard Pool Table, then come and see me.",
            "Bring me a favor and I'll start something.",
            "Win at the Pool Table, then spend 1 Favor here to start a Canteen Brawl",
            True,
        ),
    },
    "brawler_rico": {
        "escape": Line(
            "Bruno talks big. One favor from the pool table and I will shut that mouth, "
            "loud enough to drag the Canteen Guard over.",
            "One favor and Bruno goes down.",
            "A Canteen Brawl pulls the Canteen Guard away",
            True,
        ),
    },
    "canteen_cook": {
        "escape": Line(
            "Take a tray and you belong here, nobody asks questions. And, quietly: somebody left a "
            "sturdy Metal Spoon on the west mess table. I never saw it.",
            "Psst... Metal Spoon, west table.",
            "Metal Spoon on the west mess table · a full tray gives a 45s Meal Alibi",
            True,
        ),
        "tunnel": Line(
            "My spoon went missing, and now there is dirt on somebody's sleeves. "
            "Grab a tray and look hungry.",
            "Grab a tray and look hungry.",
            "A full tray gives a 45s Meal Alibi in the Mess Hall",
        ),
    },
    "bookworm_1": {
        "escape": Line(
            "There is an island blueprint in the Director's Office, south of here. It marks an old guard "
            "boat at the south dock. Damaged, but it still floats.",
            "The Director's blueprint shows a boat.",
            "Inspect the island plan in the Director's Office, south of the Library",
            True,
        ),
        "boat": Line(
            "You found timber for the boat! One of you fits the plank while the other tests it "
            "from the dock lever.",
            "One fits the plank, one pulls the lever.",
            "Fit the plank at the hull, test at the Dock Lever",
        ),
    },
    "bookworm_2": {
        "escape": Line(
            "That locked door on the east wall goes straight into Maintenance. The Service Key "
            "and a steady hand would open it.",
            "That east door is a shortcut.",
            "Library shortcut: Service Key from Security, then 3 pins",
            True,
        ),
        "boat": Line(
            "The old dock is on the east coast path. Two seats, two oars. Nobody rows out of here alone.",
            "Two seats, two oars.",
            "Both players must board the repaired boat",
        ),
    },
    "hustler_1": {
        "escape": Line(
            "Name's Eddie. Two clean shots on my table and I owe you a Favor. "
            "Around here, a favor buys a very loud distraction.",
            "Two clean shots and I owe you one.",
            "Win at the Pool Table for 1 Favor Token",
            True,
        ),
    },
    "hustler_2": {
        "escape": Line(
            "Line up with the green mark and don't baby the shot. Bruno and Rico both take favors, "
            "if you need a guard looking elsewhere.",
            "Don't baby the shot.",
            "Spend Favors on Bruno or Rico in the Mess Hall",
        ),
    },
    "athlete_1": {
        "escape": Line(
            "Three clean reps and you will feel it for a minute and a half. Heavy stuff stops feeling heavy.",
            "Three clean reps. Come on!",
            "Yard Gym: +STRENGTH for 90s, faster with heavy cargo",
        ),
    },
    "athlete_2": {
        "escape": Line(
            "You want to haul Boat Timber across this place? Lift first. It slows you to a crawl otherwise.",
            "Lift first, haul later.",
            "Boat Timber is in Storage · strength makes it faster to carry",
        ),
        "boat": Line(
            "You hauled that timber? Respect. Now sit down before you pull something.",
            "You hauled that? Respect.",
        ),
    },
    "athlete_3": {
        "escape": Line(
            "Strong arms dig faster, too. Not that anyone here would be digging.",
            "Strong arms dig faster...",
            "Strength also speeds up tunnel digging",
        ),
    },
    "athlete_4": {
        "escape": Line(
            "Don't drop the bar. The Yard Warden hears that clang from across the court.",
            "Don't drop the bar!",
            "Missed reps make noise",
        ),
    },
    "yard_walker_1": {
        "escape": Line(
            "The tower light on the coast never stops sweeping. Count its rhythm, or put it out.",
            "Count the tower light's rhythm.",
            "The Watchtower Spotlight covers the coast path",
            True,
        ),
    },
    "yard_walker_2": {
        "escape": Line(
            "The whole island runs off one Power Station down in Maintenance. Three breakers. Just saying.",
            "One power station. Three breakers.",
            "Flip 3 breakers in Maintenance for a 25s blackout",
            True,
        ),
    },
    "yard_walker_3": {
        "escape": Line(
            "When the bell rings for lockdown, be in a cell. Anywhere else and they don't ask, they grab.",
            "Bell rings, be in a cell.",
            "During lockdown only the cells are safe",
        ),
    },
}
