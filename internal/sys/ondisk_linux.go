package sys

// OnDisk is "" on Linux: its disks keep letter case, so a resolved path is already as it is on disk.
func OnDisk(string) string { return "" }
