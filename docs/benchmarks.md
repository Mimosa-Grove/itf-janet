# Benchmarks

These figures record the decode cost per node and the budget-callback cost per
node for version 0.1.0. They are one-run observations on one machine. They are
not a guarantee for another machine, another Janet version or another input
shape.

## Machine

| field | value |
|---|---|
| CPU model | Intel Core Processor (Haswell, no TSX, IBRS) |
| cores | 4 |
| memory | 12,255,084 kB |
| operating system | Linux |

## Toolchain

| field | value |
|---|---|
| Janet | 1.43.0 |
| substrate | janet-json 0.2.0, commit `c56bd6ad` |

## Inputs

The golden tree is a trace of 2,000 states. Every state carries all eleven
value forms, so the tree exercises the whole decode surface. It holds 70,014
nodes by the reader's node count.

The composite is a trace with one variable. The variable is a `#map` of 20,000
entries, and each value is a list of two booleans and one `#bigint`. It holds
140,007 nodes.

## Command

```sh
./run_tests.sh
JANET_PATH="$PWD/_build/deps" janet bench/bench-decode.janet 2000 5 20000
```

The three arguments are the state count, the run count per configuration and
the map entry count. The bench reads each input five times and reports the
shortest wall time. The timer is `os/clock`, so the figures are wall time, not
processor time.

## Runs

The bench ran five times, on a confirmed idle window. The first run after a
fresh clone is cold and is discarded. The band below is the spread of the four
remaining runs.

| run | golden decode ns/node | composite decode ns/node |
|---|---|---|
| 1, cold (discarded) | 34,467.58 | 18,450.24 |
| 2 | 31,857.38 | 18,790.57 |
| 3 | 30,738.73 | 19,653.38 |
| 4 | 33,200.98 | 19,236.93 |
| 5 | 36,056.05 | 18,589.77 |

## Results

| measurement | golden tree | composite |
|---|---|---|
| nodes | 70,014 | 140,007 |
| decode cost per node | 30,738.73 to 36,056.05 ns | 18,589.77 to 19,653.38 ns |
| callback cost per node | 1,179.86 ns (the recorded minimum) | no band claimed |

The callback figure is the difference between the two reads divided by the node
count. It includes the visit record and the callback call, not only the
callback body. The reader consults the callback once per value node. The
figure is a one-run observation. No band applies to either input. The
quantity is a difference of two timed reads and its sign changes with the
machine window. On the composite input one run read negative (-376.24 ns per
node), because the budget read came out faster than the plain read by run
noise.

## Notes

The cost covers the parse stage and the value-decode stage. The count excludes
object member names, as the budget contract states.

The figures come from one machine and one build. A different machine, a
different Janet version or a different input shape can produce different
numbers. Run the command above to measure the machine you use.
