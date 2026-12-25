from .boat_hull import view as view


def advance(game, role, mg, inputs):
    game._pump(role, mg, inputs)
