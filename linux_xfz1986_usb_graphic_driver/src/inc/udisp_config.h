#ifndef _UDISP_CONFIG_H
#define _UDISP_CONFIG_H

/*
 * Defaults for RK3506 USB display gadget used with this host driver:
 *   product string example:
 *   rk3506udisp0_R480x800_Ejpg6_Fps60_Bl300
 *
 * Probe still prefers values parsed from the USB product/interface string.
 */

#define UDISP_DEFAULT_WIDTH  480
#define UDISP_DEFAULT_HEIGHT 800

#define UDISP_USB_VENDOR_ID  0x303a
#define UDISP_USB_PRODUCT_ID 0x2986

/* tiny_jpeg quality ladder 0..N; Ejpg6 in the capability string maps to 6. */
#define UDISP_DEFAULT_JPG_QUALITY 6
#define UDISP_DEFAULT_FPS         60

/* Match board Bl300 (300 KiB) JPEG payload cap. */
#define UDISP_JPEG_MAX_SIZE (300 * 1024)

#endif
