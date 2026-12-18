#pragma once

#include <QtCore/QDir>
#include <QtCore/QFile>
#include <QtCore/QFileInfo>
#include <QtCore/QVariantMap>
#include <drm/xe_drm.h>
#include <sys/ioctl.h>
#include <vector>

class SharedGpuMemory {
public:
    static QVariantMap sample() {
        const QDir device("/sys/class/drm/card0/device");
        if (!QFileInfo(device.filePath("driver")).symLinkTarget().endsWith("/xe")) return {};
        const auto nodes = QDir(device.filePath("drm")).entryList({"renderD*"}, QDir::Dirs);
        if (nodes.isEmpty()) return {};
        QFile render("/dev/dri/" + nodes.first());
        if (!render.open(QFile::ReadOnly | QFile::Unbuffered)) return {};

        drm_xe_device_query query{};
        query.query = DRM_XE_DEVICE_QUERY_MEM_REGIONS;
        if (ioctl(render.handle(), DRM_IOCTL_XE_DEVICE_QUERY, &query) < 0
            || query.size < sizeof(drm_xe_query_mem_regions)) return {};
        std::vector<char> data(query.size);
        query.data = reinterpret_cast<quintptr>(data.data());
        if (ioctl(render.handle(), DRM_IOCTL_XE_DEVICE_QUERY, &query) < 0) return {};

        // Xe tracks TT allocations device-wide. Adding per-client fdinfo can count shared buffers twice.
        const auto *regions = reinterpret_cast<const drm_xe_query_mem_regions *>(data.data());
        if (regions->num_mem_regions > (data.size() - sizeof(*regions)) / sizeof(drm_xe_mem_region))
            return {};
        for (quint32 i = 0; i < regions->num_mem_regions; ++i) {
            const auto &r = regions->mem_regions[i];
            if (r.mem_class == DRM_XE_MEM_REGION_CLASS_SYSMEM)
                return {{"gpuShared", r.used}};
        }
        return {};
    }
};
