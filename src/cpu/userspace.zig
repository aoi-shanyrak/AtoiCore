const lib = @import("lib");
const gdt = @import("gdt.zig");
const cpuid = @import("cpuid.zig");

const ModelSpecificRegisters = enum(u32) {
    sysenter_cs_ia32 = 0x174,
    sysenter_esp_ia32 = 0x175,
    sysenter_eip_ia32 = 0x176,

    const toU32 = lib.bits.makeToU32(@This());
};

pub fn initSyscall(kernel_stack_top: u32) void {
    if (!cpuid.hasSysexit()) @panic("CPU does not support SYSENTER/SYSEXIT or MSR instructions");
    wrmsr32(ModelSpecificRegisters.sysenter_cs_ia32.toU32(), gdt.Selectors.kernel_code.toU16());
    wrmsr32(ModelSpecificRegisters.sysenter_eip_ia32.toU32(), @intFromPtr(&syscallEntry));
    wrmsr32(ModelSpecificRegisters.sysenter_esp_ia32.toU32(), kernel_stack_top);
}

// eax - num syscall
// ebx esi edi - args
// ecx - user esp
// edx - return addr
fn syscallEntry() callconv(.naked) void {
    asm volatile (
        \\sti
        \\sysexit
    );
}

pub fn jumpToUserMode(entry_point: u32, user_stack_top: u32) noreturn {
    const user_data_sel = gdt.Selectors.user_data;
    asm volatile (
        \\mov %%ax, %%ds
        \\mov %%ax, %%es
        \\mov %%ax, %%fs
        \\mov %%ax, %%gs
        \\sti
        \\sysexit
        :
        : [data_sel] "{eax}" (user_data_sel),
          [eip] "{edx}" (entry_point),
          [esp] "{ecx}" (user_stack_top),
        : .{ .memory = true });
    unreachable;
}

inline fn wrmsr32(msr: u32, value: u32) void {
    asm volatile ("wrmsr"
        :
        : [msr] "{ecx}" (msr),
          [low] "{eax}" (value),
          [high] "{edx}" (@as(u32, 0)),
    );
}
