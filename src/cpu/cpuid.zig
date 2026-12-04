const CpuidResult = struct {
    eax: u32,
    ebx: u32,
    ecx: u32,
    edx: u32,
};

inline fn cpuid(leaf: u32) CpuidResult {
    var eax: u32 = undefined;
    var ebx: u32 = undefined;
    var ecx: u32 = undefined;
    var edx: u32 = undefined;

    asm volatile ("cpuid"
        : [eax] "={eax}" (eax),
          [ebx] "={ebx}" (ebx),
          [ecx] "={ecx}" (ecx),
          [edx] "={edx}" (edx),
        : [leaf] "{eax}" (leaf),
    );
    return .{
        .eax = eax,
        .ebx = ebx,
        .ecx = ecx,
        .edx = edx,
    };
}

pub fn hasSysexit() bool {
    const max_leaf = cpuid(0).eax;
    if (max_leaf < 1) return false;

    const info = cpuid(1);

    if (info.edx & (1 << 11) == 0) return false;
    if (info.edx & (1 << 5) == 0) return false;

    const family = (info.eax >> 8) & 0xF;
    const model = (info.eax >> 4) & 0xF;
    const stepping = info.eax & 0xF;
    if (family == 6 and model < 3 and stepping < 3) return false;

    return true;
}
