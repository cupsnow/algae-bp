/* $Id$
 *
 * This file is part of the project esh-ws
 *
 * Nov 10, 2026
 *
 * @author joelai
 *
 * @file /esh-ws/agt-app/esghub/app-dk/dexatek/main_application/main_size_test.c
 * @brief main_size_test
 */

#include "tester_main.h"
#include "priv.h"

typedef struct {
	tester_section_entry_t base;
	int idx;
} tester_size2_alt2_t;

static tester_size2_alt2_t tester_size2_alt2;

static int tester_size2_main(void *ctx, int argc, const char **argv) {
	dump_argv(argc, argv);
	if (ctx == &tester_size2_alt2) {
		tester_size2_alt2_t *tester = (tester_size2_alt2_t*)ctx;
		log_d("tester_size2_alt2 matched (idx: 0x%x)\n", tester->idx);
	}
	return 0;
}

TESTER_SECTION_ENTRY(tester_size2, tester_size2_main);

static tester_size2_alt2_t tester_size2_alt2 = {
	.base = {
		.name = {"tester_size2_alt2"},
		.run = tester_size2_main,
	},
	.idx = 0x5aa588,
};
TESTER_SECTION_ENTRY_PTR(tester_size2_alt2, &tester_size2_alt2);
