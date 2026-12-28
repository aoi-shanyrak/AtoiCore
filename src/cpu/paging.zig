const PageDirectoryEntry = packed struct(u32) {};

const PageTableEntry = packed struct(u32) {
    present: bool = false,
    writable: bool = false,
    us: bool = false,
    something: u9 = 0,
    frame_address: u20 = 0,
};
