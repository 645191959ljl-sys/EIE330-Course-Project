from pathlib import Path
import sys

# Independent lookup tables describe the desired frequencies, not the RTL cutoffs.
def tickets(values, counts):
    return [value for value, count in zip(values, counts) for _ in range(count)]

weights = [[50,30,12,6,2], [35,30,18,12,5], [20,35,23,14,8], [10,15,15,40,20]]
small = tickets([1,2,3], [45,30,25])
sizes = [small, small, small, tickets([1,2,4,6], [25,40,25,10]),
         tickets([1,2,4,6,9], [25,25,20,20,10])]
counts = tickets([1,2,3], [20,50,30])
directions = [(0,0), (0,-1), (0,1), (-1,0), (1,0)]
moves, rolls = set(), set()
for line in Path(sys.argv[1]).read_text().splitlines():
    kind, *data = line.split()
    if kind == 'move':
        phase, mask, remainder, due, x, y = map(int, data)
        direction = (mask & -mask).bit_length()
        dx, dy = directions[direction]
        carry, expected = divmod(phase + 5, 8)
        assert (remainder, due, x, y) == (expected, carry if mask else 0, 50+dx, 50+dy), line
        moves.add((phase,mask))
    elif kind == 'loot':
        chest, quality, roll, count, tier, area = map(int, data)
        expected = tickets(range(5), weights[chest])[roll]
        assert (count, tier, area) == (counts[roll], expected, sizes[quality][roll]), line
        rolls.add((chest,quality,roll))
assert len(moves)==128 and len(rolls)==2000
print('PASS 128 motion inputs and 2000 loot inputs, zero mismatches')
