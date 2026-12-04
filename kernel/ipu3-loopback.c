// SPDX-License-Identifier: GPL-2.0
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <signal.h>
#include <dirent.h>
#include <math.h>
#include <time.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <linux/videodev2.h>
#include <linux/media.h>
#include <linux/v4l2-subdev.h>

#ifndef V4L2_PIX_FMT_IPU3_SBGGR10
#define V4L2_PIX_FMT_IPU3_SBGGR10 v4l2_fourcc('i', 'p', '3', 'b')
#define V4L2_PIX_FMT_IPU3_SGBRG10 v4l2_fourcc('i', 'p', '3', 'g')
#define V4L2_PIX_FMT_IPU3_SGRBG10 v4l2_fourcc('i', 'p', '3', 'G')
#define V4L2_PIX_FMT_IPU3_SRGGB10 v4l2_fourcc('i', 'p', '3', 'r')
#endif

#ifndef MEDIA_BUS_FMT_SBGGR10_1X10
#define MEDIA_BUS_FMT_SBGGR10_1X10 0x3007
#define MEDIA_BUS_FMT_SGBRG10_1X10 0x300e
#define MEDIA_BUS_FMT_SGRBG10_1X10 0x300a
#define MEDIA_BUS_FMT_SRGGB10_1X10 0x300f
#endif

#define NUM_BUFFERS 4
#define BLACK_LEVEL 64
#define MAX_RAW_VAL (1023 - BLACK_LEVEL)
#define CID_READERS ((V4L2_CID_USER_BASE | 0xf000) + 4)

static volatile sig_atomic_t g_running = 1;
static void sig_handler(int sig) {
    (void)sig;
    g_running = 0;
}

struct cap_buf {
    void *start;
    size_t length;
};

static int xioctl(int fd, unsigned long req, void *arg) {
    int r;
    do {
        r = ioctl(fd, req, arg);
    } while (r == -1 && errno == EINTR);
    return r;
}

static int is_capture_client_active(int out_fd) {
    struct v4l2_control c;
    memset(&c, 0, sizeof(c));
    c.id = CID_READERS;
    if (ioctl(out_fd, VIDIOC_G_CTRL, &c) == 0)
        return c.value;
    return 1;
}

/* Open the /dev/v4l-subdev* or /dev/video* node matching a media entity name. */
static int open_entity_dev(const char *media_path, const char *entity_name,
                           uint32_t *out_entity_id, uint32_t *out_pad0_id, uint32_t *out_pad1_id) {
    int mfd = open(media_path, O_RDWR);
    if (mfd < 0) return -1;

    struct media_v2_topology topo;
    memset(&topo, 0, sizeof(topo));
    if (xioctl(mfd, MEDIA_IOC_G_TOPOLOGY, &topo) < 0) {
        close(mfd);
        return -1;
    }

    struct media_v2_entity *ents = calloc(topo.num_entities, sizeof(*ents));
    struct media_v2_interface *intfs = calloc(topo.num_interfaces, sizeof(*intfs));
    struct media_v2_pad *pads = calloc(topo.num_pads, sizeof(*pads));
    struct media_v2_link *links = calloc(topo.num_links, sizeof(*links));
    topo.ptr_entities = (uintptr_t)ents;
    topo.ptr_interfaces = (uintptr_t)intfs;
    topo.ptr_pads = (uintptr_t)pads;
    topo.ptr_links = (uintptr_t)links;

    int dev_fd = -1;
    if (xioctl(mfd, MEDIA_IOC_G_TOPOLOGY, &topo) == 0) {
        uint32_t eid = 0;
        for (uint32_t i = 0; i < topo.num_entities; i++) {
            if (strcmp(ents[i].name, entity_name) == 0) {
                eid = ents[i].id;
                break;
            }
        }
        if (eid) {
            if (out_entity_id) *out_entity_id = eid;
            for (uint32_t i = 0; i < topo.num_pads; i++) {
                if (pads[i].entity_id == eid) {
                    if (pads[i].index == 0 && out_pad0_id) *out_pad0_id = pads[i].id;
                    if (pads[i].index == 1 && out_pad1_id) *out_pad1_id = pads[i].id;
                }
            }
            uint32_t intf_id = 0;
            for (uint32_t i = 0; i < topo.num_links; i++) {
                if ((links[i].flags & MEDIA_LNK_FL_LINK_TYPE) == MEDIA_LNK_FL_INTERFACE_LINK &&
                    links[i].sink_id == eid) {
                    intf_id = links[i].source_id;
                    break;
                }
            }
            for (uint32_t i = 0; i < topo.num_interfaces; i++) {
                if (intfs[i].id == intf_id) {
                    uint32_t maj = intfs[i].devnode.major;
                    uint32_t min = intfs[i].devnode.minor;
                    const char *prefixes[] = {"/dev/v4l-subdev", "/dev/video"};
                    for (int p = 0; p < 2 && dev_fd < 0; p++) {
                        for (int idx = 0; idx < 32; idx++) {
                            char path[64];
                            struct stat st;
                            snprintf(path, sizeof(path), "%s%d", prefixes[p], idx);
                            if (stat(path, &st) == 0 && major(st.st_rdev) == maj && minor(st.st_rdev) == min) {
                                dev_fd = open(path, O_RDWR);
                                break;
                            }
                        }
                    }
                    break;
                }
            }
        }
    }

    free(ents);
    free(intfs);
    free(pads);
    free(links);
    close(mfd);
    return dev_fd;
}

static int setup_media_pipeline(const char *media_path, const char *sensor_name,
                                const char *csi2_name, const char *cio2_name,
                                int width, int height, uint32_t *out_mbus_code) {
    uint32_t sensor_eid = 0, sensor_pad0 = 0;
    uint32_t csi2_eid = 0, csi2_pad0 = 0, csi2_pad1 = 0;
    uint32_t cio2_eid = 0, cio2_pad0 = 0;

    int sensor_fd = open_entity_dev(media_path, sensor_name, &sensor_eid, &sensor_pad0, NULL);
    int csi2_fd = open_entity_dev(media_path, csi2_name, &csi2_eid, &csi2_pad0, &csi2_pad1);
    int cio2_fd = open_entity_dev(media_path, cio2_name, &cio2_eid, &cio2_pad0, NULL);

    if (sensor_fd < 0 || csi2_fd < 0 || cio2_fd < 0) {
        fprintf(stderr, "Failed to open media entities (%s=%d %s=%d %s=%d)\n",
                sensor_name, sensor_fd, csi2_name, csi2_fd, cio2_name, cio2_fd);
        if (sensor_fd >= 0) close(sensor_fd);
        if (csi2_fd >= 0) close(csi2_fd);
        if (cio2_fd >= 0) close(cio2_fd);
        return -1;
    }
    close(cio2_fd);

    int mfd = open(media_path, O_RDWR);
    if (mfd < 0) {
        close(sensor_fd);
        close(csi2_fd);
        return -1;
    }

    struct media_link_desc link;
    memset(&link, 0, sizeof(link));
    link.source.entity = sensor_eid;
    link.source.index = 0;
    link.sink.entity = csi2_eid;
    link.sink.index = 0;
    link.flags = MEDIA_LNK_FL_ENABLED;
    if (xioctl(mfd, MEDIA_IOC_SETUP_LINK, &link) < 0) {
        perror("MEDIA_IOC_SETUP_LINK sensor->csi2");
        close(mfd);
        close(sensor_fd);
        close(csi2_fd);
        return -1;
    }

    memset(&link, 0, sizeof(link));
    link.source.entity = csi2_eid;
    link.source.index = 1;
    link.sink.entity = cio2_eid;
    link.sink.index = 0;
    link.flags = MEDIA_LNK_FL_ENABLED;
    xioctl(mfd, MEDIA_IOC_SETUP_LINK, &link);
    close(mfd);

    struct v4l2_subdev_format fmt;
    memset(&fmt, 0, sizeof(fmt));
    fmt.which = V4L2_SUBDEV_FORMAT_ACTIVE;
    fmt.pad = 0;
    fmt.format.width = width;
    fmt.format.height = height;
    fmt.format.code = MEDIA_BUS_FMT_SGRBG10_1X10;
    fmt.format.field = V4L2_FIELD_NONE;
    if (xioctl(sensor_fd, VIDIOC_SUBDEV_S_FMT, &fmt) < 0) {
        perror("VIDIOC_SUBDEV_S_FMT sensor");
        close(sensor_fd);
        close(csi2_fd);
        return -1;
    }
    uint32_t code = fmt.format.code;
    if (out_mbus_code) *out_mbus_code = code;

    /* Reasonable default exposure/gain if supported */
    struct v4l2_control ctrl;
    ctrl.id = V4L2_CID_EXPOSURE;
    ctrl.value = 1200;
    xioctl(sensor_fd, VIDIOC_S_CTRL, &ctrl);
    ctrl.id = V4L2_CID_ANALOGUE_GAIN;
    ctrl.value = 128;
    xioctl(sensor_fd, VIDIOC_S_CTRL, &ctrl);

    memset(&fmt, 0, sizeof(fmt));
    fmt.which = V4L2_SUBDEV_FORMAT_ACTIVE;
    fmt.pad = 0;
    fmt.format.width = width;
    fmt.format.height = height;
    fmt.format.code = code;
    fmt.format.field = V4L2_FIELD_NONE;
    xioctl(csi2_fd, VIDIOC_SUBDEV_S_FMT, &fmt);

    fmt.pad = 1;
    xioctl(csi2_fd, VIDIOC_SUBDEV_S_FMT, &fmt);

    close(sensor_fd);
    close(csi2_fd);
    return 0;
}

static uint32_t mbus_to_ipu3_fourcc(uint32_t mbus) {
    switch (mbus) {
        case MEDIA_BUS_FMT_SBGGR10_1X10: return V4L2_PIX_FMT_IPU3_SBGGR10;
        case MEDIA_BUS_FMT_SGBRG10_1X10: return V4L2_PIX_FMT_IPU3_SGBRG10;
        case MEDIA_BUS_FMT_SRGGB10_1X10: return V4L2_PIX_FMT_IPU3_SRGGB10;
        case MEDIA_BUS_FMT_SGRBG10_1X10:
        default:                         return V4L2_PIX_FMT_IPU3_SGRBG10;
    }
}

static uint8_t lut_r[1024], lut_g[1024], lut_b[1024];
static void rebuild_lut(double wb_r, double wb_g, double wb_b, double gain) {
    const double gamma_inv = 1.0 / 2.2;
    for (int i = 0; i < 1024; i++) {
        int val = (i > BLACK_LEVEL) ? (i - BLACK_LEVEL) : 0;
        double norm = (double)val / (double)MAX_RAW_VAL;
        double r = fmin(1.0, fmax(0.0, norm * gain * wb_r));
        double g = fmin(1.0, fmax(0.0, norm * gain * wb_g));
        double b = fmin(1.0, fmax(0.0, norm * gain * wb_b));
        lut_r[i] = (uint8_t)(pow(r, gamma_inv) * 255.0 + 0.5);
        lut_g[i] = (uint8_t)(pow(g, gamma_inv) * 255.0 + 0.5);
        lut_b[i] = (uint8_t)(pow(b, gamma_inv) * 255.0 + 0.5);
    }
}

static void unpack_ipu3_raw10_line(const uint8_t *src, uint16_t *dst, int width) {
    int x = 0;
    while (x < width) {
        int n = (width - x >= 25) ? 25 : (width - x);
        for (int k = 0; k < n; k++) {
            int bit = k * 10;
            int bi = bit >> 3;
            int bo = bit & 7;
            uint32_t w = (uint32_t)src[bi] | ((uint32_t)src[bi + 1] << 8);
            if (bi + 2 < 32)
                w |= (uint32_t)src[bi + 2] << 16;
            dst[x + k] = (uint16_t)((w >> bo) & 0x3ff);
        }
        src += 32;
        x += 25;
    }
}

static inline uint8_t clamp_u8(int v) {
    return (v < 0) ? 0 : (v > 255 ? 255 : (uint8_t)v);
}

static void debayer_and_scale_yuyv(const uint8_t *raw_bytes, int bytesperline,
                                   int in_w, int in_h, uint32_t mbus,
                                   uint16_t *unpacked, uint8_t *yuyv,
                                   int out_w, int out_h, int rotate_180) {
    for (int y = 0; y < in_h; y++) {
        unpack_ipu3_raw10_line(raw_bytes + y * bytesperline, unpacked + y * in_w, in_w);
    }

    /* Bayer parity: row_odd (0/1), col_odd (0/1) -> color 0=R, 1=G, 2=B */
    int r_y = 0, r_x = 0, b_y = 1, b_x = 1;
    if (mbus == MEDIA_BUS_FMT_SGRBG10_1X10) {
        r_y = 0; r_x = 1; b_y = 1; b_x = 0;
    } else if (mbus == MEDIA_BUS_FMT_SGBRG10_1X10) {
        r_y = 1; r_x = 0; b_y = 0; b_x = 1;
    } else if (mbus == MEDIA_BUS_FMT_SBGGR10_1X10) {
        r_y = 1; r_x = 1; b_y = 0; b_x = 0;
    }

    /* Center-crop to match out aspect ratio */
    double src_aspect = (double)in_w / (double)in_h;
    double dst_aspect = (double)out_w / (double)out_h;
    int crop_w = in_w, crop_h = in_h;
    if (src_aspect > dst_aspect) {
        crop_w = (int)(in_h * dst_aspect + 0.5);
    } else {
        crop_h = (int)(in_w / dst_aspect + 0.5);
    }
    int off_x = (in_w - crop_w) / 2;
    int off_y = (in_h - crop_h) / 2;

    for (int oy = 0; oy < out_h; oy++) {
        int sy = off_y + (oy * crop_h) / out_h;
        if (rotate_180) sy = in_h - 1 - sy;
        if (sy < 1) sy = 1;
        if (sy >= in_h - 1) sy = in_h - 2;

        const uint16_t *p_up = unpacked + (sy - 1) * in_w;
        const uint16_t *p_mid = unpacked + sy * in_w;
        const uint16_t *p_dn = unpacked + (sy + 1) * in_w;
        uint8_t *dst_row = yuyv + oy * out_w * 2;

        for (int ox = 0; ox < out_w; ox += 2) {
            uint8_t R[2], G[2], B[2];
            for (int k = 0; k < 2; k++) {
                int sx = off_x + ((ox + k) * crop_w) / out_w;
                if (rotate_180) sx = in_w - 1 - sx;
                if (sx < 1) sx = 1;
                if (sx >= in_w - 1) sx = in_w - 2;

                int py = sy & 1, px = sx & 1;
                uint16_t r_raw, g_raw, b_raw;
                if (py == r_y && px == r_x) {
                    r_raw = p_mid[sx];
                    g_raw = (p_mid[sx - 1] + p_mid[sx + 1] + p_up[sx] + p_dn[sx]) >> 2;
                    b_raw = (p_up[sx - 1] + p_up[sx + 1] + p_dn[sx - 1] + p_dn[sx + 1]) >> 2;
                } else if (py == b_y && px == b_x) {
                    b_raw = p_mid[sx];
                    g_raw = (p_mid[sx - 1] + p_mid[sx + 1] + p_up[sx] + p_dn[sx]) >> 2;
                    r_raw = (p_up[sx - 1] + p_up[sx + 1] + p_dn[sx - 1] + p_dn[sx + 1]) >> 2;
                } else if (py == r_y) {
                    g_raw = p_mid[sx];
                    r_raw = (p_mid[sx - 1] + p_mid[sx + 1]) >> 1;
                    b_raw = (p_up[sx] + p_dn[sx]) >> 1;
                } else {
                    g_raw = p_mid[sx];
                    b_raw = (p_mid[sx - 1] + p_mid[sx + 1]) >> 1;
                    r_raw = (p_up[sx] + p_dn[sx]) >> 1;
                }
                R[k] = lut_r[r_raw & 0x3ff];
                G[k] = lut_g[g_raw & 0x3ff];
                B[k] = lut_b[b_raw & 0x3ff];
            }

            int y0 = (77 * R[0] + 150 * G[0] + 29 * B[0]) >> 8;
            int y1 = (77 * R[1] + 150 * G[1] + 29 * B[1]) >> 8;
            int r_avg = (R[0] + R[1]) >> 1;
            int g_avg = (G[0] + G[1]) >> 1;
            int b_avg = (B[0] + B[1]) >> 1;
            int u = ((-43 * r_avg - 85 * g_avg + 128 * b_avg) >> 8) + 128;
            int v = ((128 * r_avg - 107 * g_avg - 21 * b_avg) >> 8) + 128;

            dst_row[ox * 2 + 0] = clamp_u8(y0);
            dst_row[ox * 2 + 1] = clamp_u8(u);
            dst_row[ox * 2 + 2] = clamp_u8(y1);
            dst_row[ox * 2 + 3] = clamp_u8(v);
        }
    }
}

int main(int argc, char **argv) {
    const char *media_path = "/dev/media0";
    const char *sensor_name = "imx258 2-001a";
    const char *csi2_name = "ipu3-csi2 0";
    const char *cio2_name = "ipu3-cio2 0";
    const char *in_video = "/dev/video0";
    const char *out_video = "/dev/video64";
    int in_w = 1048, in_h = 780;
    int out_w = 1280, out_h = 720;
    int rotate_180 = 0;
    int probe_only = 0;

    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--media") && i + 1 < argc) media_path = argv[++i];
        else if (!strcmp(argv[i], "--sensor") && i + 1 < argc) sensor_name = argv[++i];
        else if (!strcmp(argv[i], "--csi2") && i + 1 < argc) csi2_name = argv[++i];
        else if (!strcmp(argv[i], "--cio2") && i + 1 < argc) cio2_name = argv[++i];
        else if (!strcmp(argv[i], "--video") && i + 1 < argc) in_video = argv[++i];
        else if (!strcmp(argv[i], "--out") && i + 1 < argc) out_video = argv[++i];
        else if (!strcmp(argv[i], "--width") && i + 1 < argc) in_w = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--height") && i + 1 < argc) in_h = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--out-width") && i + 1 < argc) out_w = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--out-height") && i + 1 < argc) out_h = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--rotate180")) rotate_180 = 1;
        else if (!strcmp(argv[i], "--probe-only")) probe_only = 1;
    }

    signal(SIGINT, sig_handler);
    signal(SIGTERM, sig_handler);
    rebuild_lut(1.9, 1.0, 1.7, 2.0);

    int out_fd = -1;
    if (!probe_only) {
        out_fd = open(out_video, O_RDWR);
        if (out_fd < 0) {
            fprintf(stderr, "Failed to open output %s: %s\n", out_video, strerror(errno));
            return 1;
        }
        struct v4l2_format out_fmt;
        memset(&out_fmt, 0, sizeof(out_fmt));
        out_fmt.type = V4L2_BUF_TYPE_VIDEO_OUTPUT;
        out_fmt.fmt.pix.width = out_w;
        out_fmt.fmt.pix.height = out_h;
        out_fmt.fmt.pix.pixelformat = V4L2_PIX_FMT_YUYV;
        out_fmt.fmt.pix.field = V4L2_FIELD_NONE;
        out_fmt.fmt.pix.bytesperline = out_w * 2;
        out_fmt.fmt.pix.sizeimage = out_w * out_h * 2;
        if (xioctl(out_fd, VIDIOC_S_FMT, &out_fmt) < 0) {
            perror("VIDIOC_S_FMT output");
            close(out_fd);
            return 1;
        }
    }

    uint16_t *unpacked = calloc((size_t)in_w * in_h, sizeof(uint16_t));
    uint8_t *yuyv = calloc((size_t)out_w * out_h * 2, 1);
    if (!unpacked || !yuyv) return 1;

    while (g_running) {
        if (!probe_only && is_capture_client_active(out_fd) == 0) {
            usleep(100000);
            continue;
        }

        uint32_t mbus = MEDIA_BUS_FMT_SGRBG10_1X10;
        if (setup_media_pipeline(media_path, sensor_name, csi2_name, cio2_name, in_w, in_h, &mbus) < 0) {
            sleep(1);
            if (probe_only) return 1;
            continue;
        }

        int in_fd = open(in_video, O_RDWR);
        if (in_fd < 0) {
            perror("open input video");
            sleep(1);
            if (probe_only) return 1;
            continue;
        }

        struct v4l2_format in_fmt;
        memset(&in_fmt, 0, sizeof(in_fmt));
        in_fmt.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        in_fmt.fmt.pix_mp.width = in_w;
        in_fmt.fmt.pix_mp.height = in_h;
        in_fmt.fmt.pix_mp.pixelformat = mbus_to_ipu3_fourcc(mbus);
        in_fmt.fmt.pix_mp.num_planes = 1;
        in_fmt.fmt.pix_mp.field = V4L2_FIELD_NONE;
        if (xioctl(in_fd, VIDIOC_S_FMT, &in_fmt) < 0) {
            perror("VIDIOC_S_FMT input");
            close(in_fd);
            if (probe_only) return 1;
            sleep(1);
            continue;
        }
        int bpl = in_fmt.fmt.pix_mp.plane_fmt[0].bytesperline;

        struct v4l2_requestbuffers req;
        memset(&req, 0, sizeof(req));
        req.count = NUM_BUFFERS;
        req.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        req.memory = V4L2_MEMORY_MMAP;
        if (xioctl(in_fd, VIDIOC_REQBUFS, &req) < 0 || req.count < 2) {
            perror("VIDIOC_REQBUFS");
            close(in_fd);
            if (probe_only) return 1;
            sleep(1);
            continue;
        }

        struct cap_buf bufs[NUM_BUFFERS];
        memset(bufs, 0, sizeof(bufs));
        for (uint32_t i = 0; i < req.count; i++) {
            struct v4l2_plane plane;
            struct v4l2_buffer buf;
            memset(&plane, 0, sizeof(plane));
            memset(&buf, 0, sizeof(buf));
            buf.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
            buf.memory = V4L2_MEMORY_MMAP;
            buf.index = i;
            buf.length = 1;
            buf.m.planes = &plane;
            if (xioctl(in_fd, VIDIOC_QUERYBUF, &buf) < 0) break;
            bufs[i].length = plane.length;
            bufs[i].start = mmap(NULL, plane.length, PROT_READ | PROT_WRITE, MAP_SHARED, in_fd, plane.m.mem_offset);
            xioctl(in_fd, VIDIOC_QBUF, &buf);
        }

        enum v4l2_buf_type type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
        if (xioctl(in_fd, VIDIOC_STREAMON, &type) < 0) {
            perror("VIDIOC_STREAMON");
            for (uint32_t i = 0; i < req.count; i++)
                if (bufs[i].start && bufs[i].start != MAP_FAILED) munmap(bufs[i].start, bufs[i].length);
            close(in_fd);
            if (probe_only) return 1;
            sleep(1);
            continue;
        }

        printf("ipu3-loopback: streaming %s (%dx%d mbus=0x%x bpl=%d) -> %s (%dx%d)\n",
               in_video, in_w, in_h, mbus, bpl, probe_only ? "probe" : out_video, out_w, out_h);
        fflush(stdout);

        while (g_running) {
            if (!probe_only && is_capture_client_active(out_fd) == 0)
                break;

            struct v4l2_plane plane;
            struct v4l2_buffer buf;
            memset(&plane, 0, sizeof(plane));
            memset(&buf, 0, sizeof(buf));
            buf.type = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
            buf.memory = V4L2_MEMORY_MMAP;
            buf.length = 1;
            buf.m.planes = &plane;

            if (xioctl(in_fd, VIDIOC_DQBUF, &buf) < 0) {
                if (errno == EAGAIN) {
                    usleep(5000);
                    continue;
                }
                break;
            }

            debayer_and_scale_yuyv((const uint8_t *)bufs[buf.index].start, bpl,
                                   in_w, in_h, mbus, unpacked, yuyv, out_w, out_h, rotate_180);
            xioctl(in_fd, VIDIOC_QBUF, &buf);

            if (probe_only) {
                printf("probe_ok: captured frame bytesused=%u y0=%u u=%u v=%u\n",
                       plane.bytesused, yuyv[0], yuyv[1], yuyv[3]);
                g_running = 0;
                break;
            }

            ssize_t wr = write(out_fd, yuyv, (size_t)out_w * out_h * 2);
            (void)wr;
        }

        xioctl(in_fd, VIDIOC_STREAMOFF, &type);
        for (uint32_t i = 0; i < req.count; i++)
            if (bufs[i].start && bufs[i].start != MAP_FAILED) munmap(bufs[i].start, bufs[i].length);
        close(in_fd);
    }

    if (out_fd >= 0) close(out_fd);
    free(unpacked);
    free(yuyv);
    return 0;
}
