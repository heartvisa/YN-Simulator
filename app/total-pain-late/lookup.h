/* Finds a clip the way Total Pain R61 does (game build 1.0.2.1). rd() copies n bytes or returns 0. */
#include <stdint.h>
typedef int (*rd_t)(uint64_t at, void *out, uint32_t n);
static int look(rd_t rd, uint64_t base, uint32_t dict, uint32_t clip) {
    uint32_t n = 0, key = dict, bn = 0, i = 0, mn = 0, e[3], kv[2]; uint64_t tab = 0, bk = 0, en = 0, sl = 0, d = 0, map = 0, node = 0, nd[3];
    if (!rd(base + 0x7BDF420, &n, 4) || !rd(base + 0x7BDF428, &tab, 8)) return 1;
    if (n && tab) {
        uint32_t j = dict & (n - 1);
        for (int t = 0; t < 4096 && rd(tab + 8ull * j, kv, 8) && kv[0]; t++, j = (j + 1) & (n - 1))
            if (kv[0] == dict) { key = kv[1]; break; }
    }
    if (!rd(base + 0xAB3CE90, &bn, 4) || !rd(base + 0xAB3CE88, &bk, 8) || !rd(base + 0xAB3CE78, &en, 8) || !rd(base + 0xAB3CE30, &sl, 8)) return 1;
    if (!bn || !bk || !en || !sl) return 2;                       /* the game hasn't built its list yet */
    if (!rd(bk + 4ull * (key % bn), &i, 4)) return 2;
    int found = 0;
    for (int t = 0; t < 4096 && i != 0xFFFFFFFFu; t++) {
        if (!rd(en + 12ull * i, e, 12)) return 2;
        if (e[0] == key) { found = 1; break; }
        i = e[2];
    }
    if (!found) return 3;                                         /* not in the list */
    if (!rd(sl + 16ull * (e[1] & 0x3FFFFF), &d, 8) || !d) return 4; /* not in memory */
    if (!rd(d + 0x48, &map, 8) || !rd(d + 0x50, &mn, 4) || !map || !mn) return 5;
    uint64_t want = ((uint64_t)dict << 32) | clip;
    if (!rd(map + 8 * (want % mn), &node, 8)) return 5;
    for (int t = 0; t < 4096 && node; t++) {
        if (!rd(node, nd, 24)) return 5;
        if (nd[0] == want) return nd[1] ? 0 : 6;
        node = nd[2];
    }
    return 6;                                                     /* in memory without this clip */
}
static const struct { uint32_t dict, clip; const char *name; } CLIPS[12] = {
    {0xF43AEB97,0x893F271D,"left"},{0x361B6D49,0x74EEC40D,"left up"},{0xBD5054A2,0x893F271D,"fwd"},{0xD3F64BBF,0xD52E7EDE,"fwd up"},
    {0x19893AEF,0x893F271D,"bkw"},{0x51E65178,0x1B8616DE,"bkw up"},{0xF43AEB97,0x874DF244,"right"},{0x9CA65859,0x3A0877B4,"right up"},
    {0x89F1F51A,0x099B37BC,"bkwl"},{0xD0CC51B9,0xB74A435C,"bkwl up"},{0x8FAF5370,0x2A08C369,"bkwr"},{0xD0CC51B9,0x0127AC95,"bkwr up"}};
