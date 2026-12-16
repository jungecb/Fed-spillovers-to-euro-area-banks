**** LP spillover 	*****
**** Alexander Jung *****
**** October 27, 2026 *****

*ssc install boottest
*ssc install newey2

clear
capture graph drop _all
cap drop all

* choose directory here
global root "J:/spillover"


****************************************************
* 1. LOAD MONTHLY DATA
****************************************************
use "$root\monthlyfactorsdataset.dta", clear

tsset month_date


******************************
* IRF horizon
******************************

local hmax = 18

****************************************************
* WILD BOOTSTRAP SETTINGS
****************************************************
local breps = 2000
local bseed = 12345



****************************************************
* DEFINE VARIABLES (MONTHLY)
****************************************************

*--------------------------------------------------*
* Equity indices
*--------------------------------------------------*

gen bankstocks = bankstoxx_level
gen stocks     = stoxx50_level

*-------------------------------*
* A. Stocks
*     (cumulative returns, %)
*-------------------------------*
foreach var of varlist ///
    bankstocks stocks ///
    bankstocks_de bankstocks_fr ///
    bankstocks_it bankstocks_es  {

    forvalues h=0/`hmax' {

        gen `var'`h' = ///
            100*(log(f`h'.`var') - log(l.`var'))

        label variable `var'`h' "`var' (%), h=`h'"
    }
}

*-------------------------------*
* B. Exchange rate
*     (log changes, %)
*-------------------------------*
foreach var of varlist usdeur {

    forvalues h=0/`hmax' {

        gen `var'`h' = ///
            100*(log(f`h'.`var') - log(l.`var'))

        label variable `var'`h' "`var' (%), h=`h'"
    }
}

*-------------------------------*
* C. Bond yields
*     (basis-point changes)
*-------------------------------*
foreach var of varlist ///
    bankbondyields ///
    bankbondyields_sen ///
    bankbondyields_sub ///
    bankbonds_de ///
    bankbonds_fr ///
    bankbonds_it ///
    bankbonds_es  ///
	fed2yr fed5yr fed10yr ///
    ea2yr ea5yr ea10yr ///
    NFCbondyields {

    forvalues h=0/`hmax' {

        gen `var'`h' = ///
            100*(f`h'.`var' - l.`var')

        label variable `var'`h' "`var' (bp), h=`h'"
    }
}

*-------------------------------*
* D1. Credit risk / bank health
*     (percentage-point changes)
*-------------------------------*
foreach var of varlist ///
    edf_ea ///
    healthgtpca1 {

    forvalues h=0/`hmax' {

        gen `var'`h' = ///
            100*(f`h'.`var' - l.`var')

        label variable `var'`h' "`var' (pp), h=`h'"
    }
}

*-------------------------------*
* D2. Other level variables
*-------------------------------*
foreach var of varlist ///
    dtd_ea ///
    cds5yr {

    forvalues h=0/`hmax' {

        gen `var'`h' = ///
            f`h'.`var' - l.`var'

        label variable `var'`h' "`var', h=`h'"
    }
}

*-------------------------------*
* E. Macro activity variables
*     (cumulative % changes)
*-------------------------------*
foreach var of varlist ///
    hicp_ea ///
    ip_ea ///
    gdp {

    forvalues h=0/`hmax' {

        gen `var'`h' = ///
            100*(log(f`h'.`var') - log(l.`var'))

        label variable `var'`h' "`var' (%), h=`h'"
    }
}

*-------------------------------*
* F. Lending rates / spreads
*     (basis-point changes)
*-------------------------------*
foreach var of varlist ///
    lendr_nfc ///
    lendr_hh ///
    ldmargin ///
    ir {

    forvalues h=0/`hmax' {

        gen `var'`h' = ///
            100*(f`h'.`var' - l.`var')

        label variable `var'`h' "`var' (bp), h=`h'"
    }
}

*-------------------------------*
* G. Loan growth rates
*     (percentage-point changes)
*-------------------------------*
foreach var of varlist ///
    loans ///
    loan_nfc ///
    loan_hh {

    forvalues h=0/`hmax' {

        gen `var'`h' = ///
            f`h'.`var' - l.`var'

        label variable `var'`h' "`var' (pp), h=`h'"
    }
}



****************************************************
* 1. DEFINE SAMPLE (post-crisis)
****************************************************

* Baseline sample
gen post = month_date >= tm(2008m10) & month_date <= tm(2020m1)

* Check ZLB period only
*gen post = month_date >= tm(2008m12) & month_date <= tm(2015m12)

****************************************************
* SHOCK SIGN NORMALIZATION
*
* Positive shock = monetary easing
* RAW SHOCKS (NO STANDARDISATION)
****************************************************

tempname b

* CMP, OFG, DFG -> Fed 2Y

foreach s in cmp ofg dfg {

    quietly regress fed2yr0 `s' if post==1

    scalar `b' = _b[`s']

    di "`s' impact on Fed2yr = " scalar(`b')

    if scalar(`b') > 0 {

        gen `s'_ease = -`s'

        di "`s' flipped"
    }
    else {

        gen `s'_ease = `s'

        di "`s' unchanged"
    }
}

* LSAP -> Fed 10Y

quietly regress fed10yr0 lsap_gj if post==1

scalar `b' = _b[lsap_gj]

di "lsap_gj impact on Fed10yr = " scalar(`b')

if scalar(`b') > 0 {
    gen lsap_gj_ease = -lsap_gj
    di "lsap_gj flipped"
}
else {
    gen lsap_gj_ease = lsap_gj
    di "lsap_gj unchanged"
}



label variable cmp_ease      "CMP easing shock"
label variable ofg_ease      "Odyssean FG easing shock"
label variable lsap_gj_ease  "LSAP easing shock"
label variable dfg_ease      "Delphic FG easing shock"


****************************************************
* BLS ANALYSIS 
****************************************************

****************************************************
* 1. THREE-MONTH SHOCK SUMS
*
* January BLS: Oct-Dec
* April BLS:   Jan-Mar
* July BLS:    Apr-Jun
* October BLS: Jul-Sep
****************************************************

gen cmp_q = ///
    L1.cmp_ease + L2.cmp_ease + L3.cmp_ease

gen ofg_q = ///
    L1.ofg_ease + L2.ofg_ease + L3.ofg_ease

gen lsap_q = ///
    L1.lsap_gj_ease + L2.lsap_gj_ease + L3.lsap_gj_ease

gen dfg_q = ///
    L1.dfg_ease + L2.dfg_ease + L3.dfg_ease
/*
****************************************************
* ALTERNATIVE THREE-MONTH SHOCK SUMS
*
* January BLS: Nov-Jan
* April BLS:   Feb-Apr
* July BLS:    May-Jul
* October BLS: Aug-Oct
****************************************************

gen cmp_q = ///
    cmp_ease + L1.cmp_ease + L2.cmp_ease

gen ofg_q = ///
    ofg_ease + L1.ofg_ease + L2.ofg_ease

gen lsap_q = ///
    lsap_gj_ease + L1.lsap_gj_ease + L2.lsap_gj_ease

gen dfg_q = ///
    dfg_ease + L1.dfg_ease + L2.dfg_ease
*/

merge 1:1 month_date using "$root\BLS_quarterly.dta"
keep if _merge==3
drop _merge

* switch to quarterly analysis
gen qdate = qofd(dofm(month_date))
format qdate %tq

tsset qdate

****************************************************
* QUARTERLY LP SETTINGS
****************************************************
local hq     = 8
local H1     = `hq' + 1
local block  = 4              // block length in quarters (try 2 as robustness)
local wtype  = "webb"         // "webb" or "rademacher"
local rwreps = 2000
local bseed  = 12345
set seed `bseed'

local depvars cs_nfc cs_hh ld_nfc ld_hh
local titles  `" "NFC credit standards" "HH credit standards" "NFC loan demand" "HH loan demand" "'
local units   `" "Net percentage points" "Net percentage points" "Net percentage points" "Net percentage points" "'
local K  : word count `depvars'
local S  = 4
local NR = `K'*`H1'

****************************************************
* QUARTERLY LP VARIABLES AND LAGS
****************************************************
sort qdate
foreach y of local depvars {
    forvalues h = 0/`hq' {
        capture drop `y'`h'
        gen `y'`h' = F`h'.`y' - L.`y'
        label variable `y'`h' "`y', h=`h'"
    }
    capture drop L1_`y'
    gen L1_`y' = L.`y'
}

local base_q cmp_q ofg_q lsap_q dfg_q

* calendar-based blocks within the estimation sample
capture drop block_id_q bid
gen block_id_q = floor((qdate - tq(2008q4))/`block') + 1 if post==1
egen bid = group(block_id_q) if post==1
quietly summarize bid
local G = r(max)
global G_clusters = `G'
di "Number of blocks G = `G'"

tempfile qdata
save `qdata'

****************************************************
* MATA FUNCTIONS
****************************************************
mata:
mata clear
void rw_collect(string scalar yvar, string scalar xvars, string scalar touse,
                string scalar uvar, string scalar bvar,
                real scalar G, real scalar nshock)
{
    external real matrix D, BH
    real matrix X, Q, C, g
    real colvector y, u, bid, b
    real scalar i
    y   = st_data(., yvar, touse)
    X   = st_data(., tokens(xvars), touse)
    X   = X, J(rows(X), 1, 1)
    u   = st_data(., uvar, touse)
    bid = st_data(., bvar, touse)
    Q   = invsym(cross(X, X))
    b   = Q * cross(X, y)
    C   = (X * Q[., 1..nshock]) :* u
    g   = J(G, nshock, 0)
    for (i = 1; i <= rows(C); i++) g[bid[i], .] = g[bid[i], .] + C[i, .]
    D   = D, g
    BH  = BH, b[1..nshock]'
}
real rowvector rw_p(real rowvector t, real matrix Ts)
{
    real colvector ord, maxt
    real rowvector padj
    real scalar J, R, k, pk, prev
    J = cols(t); R = rows(Ts)
    ord = order(t', -1); padj = J(1, J, .); prev = 0
    for (k = 1; k <= J; k++) {
        maxt = rowmax(Ts[., ord[|k \ J|]'])
        pk   = (1 + sum(maxt :>= t[ord[k]])) / (R + 1)
        prev = max((prev, pk)); padj[ord[k]] = prev
    }
    return(padj)
}
real scalar maxt_cv(real matrix Ts, real scalar level)
{
    real colvector m
    m = sort(rowmax(Ts), 1)
    return(m[ceil(level * rows(m))])
}
end

****************************************************
* ESTIMATE ALL LPs
****************************************************
use `qdata', clear
tsset qdate
mata: D = J(`G', 0, .); BH = J(1, 0, .); SENW = J(1, 0, .); NOBS = J(1, 0, .)

foreach y of local depvars {
    local xvars `base_q' L1_`y'          // shocks FIRST
    forvalues h = 0/`hq' {
        capture drop _touse _uhat
        gen byte _touse = (post==1)
        markout _touse `y'`h' `xvars' bid
        quietly newey2 `y'`h' `xvars' if _touse, lag(`h') force
        matrix nw = (_se[cmp_q], _se[ofg_q], _se[lsap_q], _se[dfg_q])
        mata: SENW = SENW, st_matrix("nw")
        quietly regress `y'`h' `xvars' if _touse
        mata: NOBS = NOBS, J(1, `S', `e(N)')
        predict double _uhat if _touse, resid
        mata: rw_collect("`y'`h'", "`xvars'", "_touse", "_uhat", "bid", `G', `S')
        di "Collected `y' h=`h'  N=" e(N)
    }
}

****************************************************
* JOINT BLOCK WILD BOOTSTRAP + ROMANO-WOLF
* column order: outcome k (outer), horizon h, shock s (inner)
****************************************************
mata:
R  = strtoreal(st_local("rwreps"))
S  = strtoreal(st_local("S")); K = strtoreal(st_local("K"))
H1 = strtoreal(st_local("H1"))
G  = rows(D)
D  = D * sqrt(G/(G-1))                         // CR1 small-cluster factor
if (st_local("wtype") == "webb") {
    vals = (-sqrt(1.5) \ -1 \ -sqrt(0.5) \ sqrt(0.5) \ 1 \ sqrt(1.5))
    W = colshape(vals[ceil(6*runiform(R*G, 1))], G)
}
else W = 2 * (runiform(R, G) :>= 0.5) :- 1     // common to ALL regressions
Ds   = W * D
SEB  = sqrt(colsum(Ds:^2) / R)
T    = abs(Ds) :/ SEB
TOBS = abs(BH) :/ SEB

CV  = J(1, cols(BH), .)
PRW = J(1, cols(BH), .)
for (s = 1; s <= S; s++) {
    idx = s :+ S :* (0..(K*H1-1))
    CV[idx]  = J(1, K*H1, maxt_cv(T[., idx], 0.95))
    PRW[idx] = rw_p(TOBS[idx], T[., idx])
    printf("shock %f: max-t critical value over %f responses = %6.3f\n",
           s, K*H1, CV[idx[1]])
}
CVI = J(1, cols(BH), .)
for (s = 1; s <= S; s++) {
    for (k = 1; k <= K; k++) {
        idk = s :+ S :* (((k-1)*H1) :+ (0..(H1-1)))
        CVI[idk] = J(1, H1, maxt_cv(T[., idk], 0.95))
    }
}
M = J(K*H1, 2 + 7*S, .)
r = 0
for (k = 1; k <= K; k++) {
    for (h = 0; h < H1; h++) {
        r++
        M[r, 1] = k; M[r, 2] = h
        for (s = 1; s <= S; s++) {
            j = ((k-1)*H1 + h)*S + s
            M[r, (2 + (s-1)*7 + 1)..(2 + s*7)] = (BH[j], SENW[j], SEB[j], CV[j], CVI[j], PRW[j], NOBS[j])
        }
    }
}
st_matrix("RES", M)
end

local cn k h
foreach v in cmp ofg lsap dfg {
    local cn `cn' b_`v' se_`v' seboot_`v' cv_`v' cvirf_`v' prw_`v' nobs_`v'
}
matrix colnames RES = `cn'
clear
svmat RES, names(col)

****************************************************
* BANDS
****************************************************
scalar z68 = invnormal(0.84)
scalar z95 = invnormal(0.975)
foreach v in cmp ofg lsap dfg {
    gen ub68_`v' = b_`v' + z68*seboot_`v'
    gen lb68_`v' = b_`v' - z68*seboot_`v'
    gen ub95_`v' = b_`v' + z95*seboot_`v'
    gen lb95_`v' = b_`v' - z95*seboot_`v'
    gen ubrw_`v' = b_`v' + cv_`v'*seboot_`v'
    gen lbrw_`v' = b_`v' - cv_`v'*seboot_`v'
    gen ratio_`v' = seboot_`v'/se_`v'
}
summarize ratio_*

****************************************************
* COEFFICIENT TABLE -> .dta, .csv, .xlsx (+ Codebook sheet)
****************************************************
preserve
keep k h b_* se_* seboot_* cv_* cvirf_* prw_* nobs_* ///
     ub68_* lb68_* ub95_* lb95_* ubrw_* lbrw_*
reshape long b_ se_ seboot_ cv_ cvirf_ prw_ nobs_ ///
             ub68_ lb68_ ub95_ lb95_ ubrw_ lbrw_, i(k h) j(shock) string
rename *_ *

gen shocknum = 1*(shock=="cmp") + 2*(shock=="ofg") + 3*(shock=="lsap") + 4*(shock=="dfg")
gen str20 outcome_var = ""
gen str30 outcome     = ""
gen str30 unit        = ""
local i = 0
foreach y of local depvars {
    local ++i
    replace outcome_var = "`y'"                         if k==`i'
    replace outcome     = `"`: word `i' of `titles''"'  if k==`i'
    replace unit        = `"`: word `i' of `units''"'   if k==`i'
}
rename (se seboot cv cvirf prw) (se_nw se_boot cv_rw cv_irf p_rw)
gen G_clusters = $G_clusters
gen breps      = `rwreps'
gen byte sig_rw = (p_rw < 0.05) if !missing(p_rw)
order outcome outcome_var unit shock shocknum h nobs b se_nw se_boot ///
      lb68 ub68 lb95 ub95 cv_rw lbrw ubrw cv_irf p_rw sig_rw
sort k shocknum h
format b se_* lb* ub* cv_* %12.6f

label variable k          "Outcome number (1-4)"
label variable outcome    "Outcome (label)"
label variable outcome_var "Outcome (Stata variable)"
label variable unit       "Unit of response"
label variable shock      "Shock: cmp, ofg, lsap, dfg (positive = easing)"
label variable h          "Horizon in quarters; y(t+h) - y(t-1)"
label variable nobs       "Observations in regression"
label variable b          "LP coefficient (response to 3-month sum of easing shock)"
label variable se_nw      "Newey-West SE, lag = h"
label variable se_boot    "Block wild bootstrap SE (`block'-quarter blocks, `wtype' weights)"
label variable lb68       "Lower 68% pointwise (b - z*se_boot)"
label variable ub68       "Upper 68% pointwise"
label variable lb95       "Lower 95% pointwise"
label variable ub95       "Upper 95% pointwise"
label variable cv_rw      "95% max-t critical value, family = `NR' responses per shock"
label variable lbrw       "Lower 95% max-t (sup-t) band"
label variable ubrw       "Upper 95% max-t (sup-t) band"
label variable cv_irf     "95% max-t critical value within one IRF (`H1' horizons), info only"
label variable p_rw       "Romano-Wolf stepdown p-value, same family (`NR' responses per shock)"
label variable sig_rw     "1 if p_rw < 0.05"

save "$root\IRF_coefficients_quarterly_BLS_FigureA7.dta", replace
export delimited using "$root\IRF_coefficients_quarterly_BLS_FigureA7.csv", replace datafmt
capture erase "$root\IRF_coefficients_quarterly_BLS.xlsx"
export excel using "$root\IRF_coefficients_quarterly_BLS_FigureA7.xlsx", ///
    sheet("Coefficients") firstrow(variables) replace
describe, replace clear
keep position name type format varlab
rename varlab description
capture export excel using "$root\IRF_coefficients_quarterly_BLS_FigureA7.xlsx", ///
    sheet("Codebook") firstrow(variables) sheetmodify
if _rc {
    export excel using "$root\IRF_coefficients_quarterly_BLS_codebook_FigureA7.xlsx", ///
        sheet("Codebook") firstrow(variables) replace
}
restore

file open cb using "$root\IRF_coefficients_quarterly_FigureA7_BLS_README.txt", write replace
file write cb "IRF coefficient tables (quarterly LP, BLS outcomes, Fed G-J shocks)" _n ///
 "One row per outcome x shock x horizon." _n _n ///
 "outcome     : NFC/HH credit standards, NFC/HH loan demand (net percentage points)" _n ///
 "shock       : cmp, ofg, lsap, dfg; positive = easing; 3-month sum of monthly shocks preceding the BLS month" _n ///
 "h           : horizon in quarters; change y(t+h) - y(t-1)" _n ///
 "nobs        : observations in the regression" _n ///
 "b           : LP coefficient" _n ///
 "se_nw       : Newey-West SE (lag = h)" _n ///
 "se_boot     : block wild bootstrap SE (`block'-quarter blocks, `wtype' weights, CR1 factor)" _n ///
 "lb68/ub68, lb95/ub95 : pointwise intervals, b -/+ z*se_boot" _n ///
 "cv_rw, lbrw/ubrw : 95% max-t (sup-t) band, FWER over `NR' responses (`K' outcomes x `H1' horizons) per shock" _n ///
 "p_rw        : Romano-Wolf stepdown p-value, same family of `NR' responses per shock" _n ///
 "sig_rw      : 1 if p_rw < 0.05" _n ///
 "cv_irf      : 95% max-t critical value within one IRF (`H1' horizons), information only" _n ///
 "G_clusters  : number of blocks; breps = bootstrap replications" _n
file close cb

****************************************************
* GRAPHS
****************************************************
forvalues k = 1/`K' {
    local rowtitle : word `k' of `titles'
    local unit     : word `k' of `units'
    local xt = cond(`k'==`K', "Quarters", "")
    local s = 0
    foreach v in cmp ofg lsap dfg {
        local ++s
        local col : word `s' of navy forest_green maroon dkorange
        local lab : word `s' of CMP OFG LSAP DFG
        if `s'==1 {
            local ttl "`rowtitle' - `lab'"
            local yt  "`unit'"
        }
        else {
            local ttl "`lab'"
            local yt  ""
        }
        twoway ///
         (rarea ub95_`v' lb95_`v' h if k==`k', color(gs12%30)) ///
         (rarea ub68_`v' lb68_`v' h if k==`k', color(gs8%50)) ///
         (line ubrw_`v' h if k==`k', lcolor(black) lwidth(medthin) lpattern(dash)) ///
         (line lbrw_`v' h if k==`k', lcolor(black) lwidth(medthin) lpattern(dash)) ///
         (line b_`v'    h if k==`k', lcolor(`col') lwidth(medthick)), ///
         title("`ttl'") xtitle("`xt'") ytitle("`yt'") legend(off) ///
         xlabel(0(1)`hq') xscale(range(0 `hq') noextend) ///
         yline(0, lcolor(black) lwidth(medthin) lpattern(solid)) ///
         name(g_`v'_bls`k', replace)
    }
}
forvalues k = 1/4 {
    graph combine g_cmp_bls`k' g_ofg_bls`k' g_lsap_bls`k' g_dfg_bls`k', cols(4) ///
        ycommon xcommon imargin(vsmall) graphregion(color(white)) name(blsrow`k', replace)
}
graph combine blsrow1 blsrow2 blsrow3 blsrow4, cols(1) imargin(tiny) ///
    graphregion(color(white)) name(BLS_IRFs, replace)
graph export "$root\FigureA7_IRFs_BLS_Quarterly_RW.png", replace width(6000)




