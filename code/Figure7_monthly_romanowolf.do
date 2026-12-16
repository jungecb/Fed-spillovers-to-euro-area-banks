**** LP spillover 	*****
**** Alexander Jung *****
**** December 16, 2026 *****

*ssc install newey2

clear
capture graph drop _all
cap drop all

* choose directory here
global root "J:/spillover"

****************************************************
* 1. LOAD DATA
****************************************************
use "$root\monthlyfactorsdataset.dta", clear

tsset month_date


******************************
* IRF horizon
******************************

local hmax = 24

****************************************************
* WILD BOOTSTRAP SETTINGS
****************************************************
local breps = 2000
local bseed = 12345
local block = 6


****************************************************
* ZLB DUMMY
****************************************************

gen byte ZLB = (month_date >= tm(2008m12) & month_date <= tm(2015m12))


******************************************************
* OVERLAPPING FED-ECB ANNOUNCEMENTS AND CRISIS EVENTS
******************************************************

gen byte overlap = inlist(month_date, ///
    tm(2008m10), ///
    tm(2008m11), ///
    tm(2009m11), ///
	tm(2010m04), ///
    tm(2010m11), ///
    tm(2011m08), ///
	tm(2011m11), ///
    tm(2012m08), ///
    tm(2013m05), ///
    tm(2013m07))
	




****************************************************
* DEFINE LP VARIABLES (MONTHLY)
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
* CHECK GENERATED LP VARIABLES
****************************************************

foreach h of numlist 0/`hmax' {

    quietly count if !missing(bankbondyields`h')
    di "h=`h'  bankbondyields  N = " r(N)

    quietly count if !missing(bankstocks`h')
    di "h=`h'  bankstocks      N = " r(N)

    quietly count if !missing(loans`h')
    di "h=`h'  loans           N = " r(N)

    quietly count if !missing(lendr_nfc`h')
    di "h=`h'  lendr_nfc       N = " r(N)
}

global slist1 cmp ofg lsap_gj dfg


label variable cmp "CMP"
label variable ofg "Odyssean FG"
label variable lsap_gj "LSAP"
label variable dfg "Delphic FG"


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

reg fed2yr0 cmp_ease if post==1
di "CMP beta = " _b[cmp_ease]

reg fed2yr0 ofg_ease if post==1
di "OFG beta = " _b[ofg_ease]

reg fed10yr0 lsap_gj_ease if post==1
di "LSAP beta = " _b[lsap_gj_ease]

reg fed2yr0 dfg_ease if post==1
di "DFG beta = " _b[dfg_ease]

label variable cmp_ease      "CMP easing shock"
label variable ofg_ease      "Odyssean FG easing shock"
label variable lsap_gj_ease  "LSAP easing shock"
label variable dfg_ease      "Delphic FG easing shock"

****************************************************
* FIRST-STAGE INSTRUMENT STRENGTH
****************************************************

reg fed2yr0 ///
    cmp_ease ///
    `macro' ///
    `control' ///
    if post==1 & overlap==0

display "F-stat = " (_b[cmp_ease]/_se[cmp_ease])^2

reg fed2yr0 ///
    ofg_ease ///
    `macro' ///
    `control' ///
    if post==1 & overlap==0

display "F-stat = " (_b[ofg_ease]/_se[ofg_ease])^2

reg fed10yr0 ///
    lsap_gj_ease ///
    `macro' ///
    `control' ///
    if post==1 & overlap==0

display "F-stat = " (_b[lsap_gj_ease]/_se[lsap_gj_ease])^2

reg fed2yr0 ///
    dfg_ease ///
    `macro' ///
    `control' ///
    if post==1 & overlap==0

display "F-stat = " (_b[dfg_ease]/_se[dfg_ease])^2

****************************************************
* 2. CREATE LAG VARIABLES
****************************************************

foreach v in ///
    cmp_ease ///
    ofg_ease ///
    lsap_gj_ease ///
    dfg_ease {

    forvalues l = 1/4 {
        gen L`l'_`v' = L`l'.`v'
    }
}

* ECB control lags
foreach v in ois_1month {
    forvalues l = 1/4 {
        gen L`l'_`v' = L`l'.`v'
    }
}

*----------------------------------*
*
* Macro controls
*
*----------------------------------*

foreach v in ADS usdeur hicp_ea ip_ea {
    forvalues l = 1/4 {
        gen L`l'_`v' = L`l'.`v'
    }
}

*----------------------------------*
* Dependent-variable lags
*----------------------------------*

foreach v in ///
    bankbondyields ///
    bankstocks ///
    edf_ea ///
    healthgtpca1 ///
    lendr_nfc ///
    lendr_hh ///
    loan_nfc ///
    loan_hh ///
    hicp_ea ///
    gdp {

    forvalues l = 1/4 {
        capture gen L`l'_`v' = L`l'.`v'
    }
}


****************************************************
* PARAMETERS (DEFINE ONLY ONCE!)
****************************************************
*local reps = 10
*local sims = 50
*local reps = 999
*local sims = 300
*set seed 12345

****************************************************
* BLOCK IDENTIFIER FOR WILD BOOTSTRAP
* block length = maximum LP horizon
****************************************************
sort month_date

capture drop block_id
gen block_id = floor((_n + `block' - 1)/`block')

****************************************************
* SAVE FULL DATA (CRUCIAL FOR RW + MC)
****************************************************
tempfile fulldata
save `fulldata'
****************************************************
* STORAGE FOR LP RESULTS
****************************************************
tempfile results
tempname handle



****************************************************
* 4. DEFINE VARIABLE LISTS (NO L. OPERATORS)
****************************************************

local base ///
    cmp_ease ///
    ofg_ease ///
    lsap_gj_ease ///
    dfg_ease

local lags

foreach s in ///
    cmp_ease ///
    ofg_ease ///
    lsap_gj_ease ///
    dfg_ease {

    forvalues l=1/4 {
        local lags `lags' L`l'_`s'
    }
}

local macro
foreach v in ADS usdeur  {
    forvalues l=1/4 {
        local macro `macro' L`l'_`v'
    }
}

local control ois_1month
forvalues l=1/4 {
    local control `control' L`l'_ois_1month
}

***********************************************************************
* SETTINGS FOR RW
***********************************************************************
local depvars lendr_nfc lendr_hh loan_nfc loan_hh
local titles  `" "NFC lending rate" "HH lending rate" "NFC loan growth" "HH loan growth" "'
local units   `" "Basis points" "Basis points" "Percentage points" "Percentage points" "'
local K  : word count `depvars'
local S  = 4
local H1 = `hmax' + 1
local NR = `K'*`H1'
local rwreps = 2000
set seed `bseed'

***********************************************************************
* MATA FUNCTIONS (same as daily)
***********************************************************************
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

***********************************************************************
* ESTIMATE ALL LPs (point estimates, NW SEs, influence terms)
***********************************************************************
use `fulldata', clear
tsset month_date
capture drop bid
egen bid = group(block_id) if post==1 & overlap==0
quietly summarize bid
local G = r(max)
global G_clusters = `G'
di "Number of blocks G = `G'"

mata: D = J(`G', 0, .); BH = J(1, 0, .); SENW = J(1, 0, .); NOBS = J(1, 0, .)

foreach y of local depvars {
    local ylags L1_`y' L2_`y' L3_`y' L4_`y'
    local xvars `base' `ylags' `lags' `macro' `control'   // shocks FIRST
    forvalues h = 0/`hmax' {
        capture drop _touse _uhat
        gen byte _touse = (post==1 & overlap==0)
        markout _touse `y'`h' `xvars' bid
        local nwlag = min(`h',12)
        quietly newey2 `y'`h' `xvars' if _touse, lag(`nwlag') force
        matrix nw = (_se[cmp_ease], _se[ofg_ease], _se[lsap_gj_ease], _se[dfg_ease])
        mata: SENW = SENW, st_matrix("nw")
        quietly regress `y'`h' `xvars' if _touse
        mata: NOBS = NOBS, J(1, `S', `e(N)')
        predict double _uhat if _touse, resid
        mata: rw_collect("`y'`h'", "`xvars'", "_touse", "_uhat", "bid", `G', `S')
        di "Collected `y' h=`h'"
    }
}

***********************************************************************
* JOINT BLOCK WILD BOOTSTRAP + ROMANO-WOLF
* column order: outcome k (outer), horizon h, shock s (inner)
***********************************************************************
mata:
R  = strtoreal(st_local("rwreps"))
S  = strtoreal(st_local("S")); K = strtoreal(st_local("K"))
H1 = strtoreal(st_local("H1"))
G  = rows(D)
W  = 2 * (runiform(R, G) :>= 0.5) :- 1      // common to ALL regressions
Ds = W * D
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

***********************************************************************
* BANDS
***********************************************************************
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

***********************************************************************
* COEFFICIENT TABLE (long) -> .dta, .xlsx, .csv
***********************************************************************
preserve
keep k h b_* se_* seboot_* cv_* cvirf_* prw_* nobs_* ///
     ub68_* lb68_* ub95_* lb95_* ubrw_* lbrw_*
reshape long b_ se_ seboot_ cv_ cvirf_ prw_ nobs_ ///
             ub68_ lb68_ ub95_ lb95_ ubrw_ lbrw_, i(k h) j(shock) string
rename *_ *

gen shocknum = 1*(shock=="cmp") + 2*(shock=="ofg") + 3*(shock=="lsap") + 4*(shock=="dfg")
gen str20 outcome_var = ""
gen str20 outcome     = ""
gen str20 unit        = ""
local i = 0
foreach y of local depvars {
    local ++i
    replace outcome_var = "`y'"                      if k==`i'
    replace outcome     = `"`: word `i' of `titles''"' if k==`i'
    replace unit        = `"`: word `i' of `units''"'  if k==`i'
}
gen figure    = cond(k<=2, 1, 2)
gen panel_row = cond(k<=2, k, k-2)
rename (se seboot cv cvirf prw) (se_nw se_boot cv_rw cv_irf p_rw)
gen G_clusters = $G_clusters
gen breps      = `rwreps'
gen byte sig_rw = (p_rw < 0.05) if !missing(p_rw)

order figure panel_row outcome outcome_var unit shock shocknum h nobs ///
      b se_nw se_boot lb68 ub68 lb95 ub95 cv_rw lbrw ubrw cv_irf p_rw sig_rw
sort figure k shocknum h
format b se_* lb* ub* cv_* %12.6f

label variable figure     "1 = lending rates (NFC, HH); 2 = loan growth (NFC, HH)"
label variable outcome    "Outcome (label)"
label variable outcome_var "Outcome (Stata variable)"
label variable unit       "Unit of response"
label variable shock      "Shock: cmp, ofg, lsap, dfg (positive = easing)"
label variable h          "Horizon in months; y(t+h) - y(t-1)"
label variable nobs       "Observations in regression"
label variable b          "LP coefficient"
label variable se_nw      "Newey-West SE, lag = min(h,12)"
label variable se_boot    "Block wild bootstrap SE (6-month blocks)"
label variable lb68       "Lower 68% pointwise (b - z*se_boot)"
label variable ub68       "Upper 68% pointwise"
label variable lb95       "Lower 95% pointwise"
label variable ub95       "Upper 95% pointwise"
label variable cv_rw   "95% max-t critical value, family = `NR' responses per shock"
label variable cv_irf  "95% max-t critical value within one IRF (`H1' horizons), info only"
label variable p_rw    "Romano-Wolf stepdown p-value, same family (`NR' responses per shock)"
label variable lbrw       "Lower 95% max-t (sup-t) band"
label variable ubrw       "Upper 95% max-t (sup-t) band"
label variable sig_rw     "1 if p_rw < 0.05"

save ///
    "$root\IRF_coefficients_monthly_lending_Figure7.dta", ///
    replace

export delimited using ///
    "$root\IRF_coefficients_monthly_lending_Figure7.csv", ///
    replace datafmt

capture erase "$root\IRF_coefficients_monthly_lending_Figure7.xlsx"
export excel using "$root\IRF_coefficients_monthly_lending_Figure7.xlsx", ///
    sheet("Coefficients") firstrow(variables) replace

* Codebook sheet
describe, replace clear
keep position name type format varlab
rename varlab description
capture export excel using "$root\IRF_coefficients_monthly_lending_Figure7.xlsx", ///
    sheet("Codebook") firstrow(variables) sheetmodify
if _rc {
    export excel using "$root\IRF_coefficients_monthly_codebook_lending_Figure7.xlsx", ///
        sheet("Codebook") firstrow(variables) replace
}
restore

* README 
file open cb using "$root\IRF_coefficients_monthly_lending_Figure7_README.txt", write replace
file write cb "IRF coefficient tables (monthly LP, Fed G-J shocks)" _n ///
 "One row per outcome x shock x horizon." _n _n ///
  "figure      : 1 = lending rates (NFC, HH); 2 = loan growth (NFC, HH)" _n ///
 "outcome     : outcome (unit in 'unit'); outcome_var = Stata variable" _n ///
 "shock       : cmp, ofg (Odyssean FG), lsap, dfg (Delphic FG); positive = easing" _n ///
 "h           : horizon in months; change y(t+h) - y(t-1); lending rates in bp, loan growth (annual growth rate) in pp" _n ///
 "nobs        : observations in the regression" _n ///
 "b           : LP coefficient" _n ///
 "se_nw       : Newey-West SE (lag = min(h,12))" _n ///
 "se_boot     : block wild bootstrap SE (6-month blocks)" _n ///
 "lb68/ub68, lb95/ub95 : pointwise intervals, b -/+ z*se_boot" _n ///
 "cv_rw, lbrw/ubrw : 95% max-t (sup-t) band, FWER over `NR' responses (`K' outcomes x `H1' horizons) per shock" _n ///
 "p_rw        : Romano-Wolf stepdown p-value, same family of `NR' responses per shock" _n ///
 "cv_irf      : 95% max-t critical value within one IRF (`H1' horizons), information only" _n ///
 "sig_rw      : 1 if p_rw < 0.05" _n ///
 "G_clusters  : number of 6-month blocks; breps = bootstrap replications" _n
file close cb

***********************************************************************
* GRAPHS
***********************************************************************
forvalues k = 1/`K' {
    local rowtitle : word `k' of `titles'
    local unit     : word `k' of `units'
    local xt = cond(`k'==`K', "Months", "")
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
         xlabel(0(6)`hmax') xscale(range(0 `hmax') noextend) ///
         yline(0, lcolor(black) lwidth(medthin) lpattern(solid)) ///
         name(g_`v'_`k', replace)
    }
}
graph combine g_cmp_1 g_ofg_1 g_lsap_1 g_dfg_1, cols(4) ycommon xcommon ///
    imargin(vsmall) graphregion(color(white)) name(row1, replace)
graph combine g_cmp_2 g_ofg_2 g_lsap_2 g_dfg_2, cols(4) ycommon xcommon ///
    imargin(vsmall) graphregion(color(white)) name(row2, replace)
graph combine row1 row2, cols(1) imargin(tiny) graphregion(color(white)) name(finalgraph1, replace)
graph export "$root\Figure7a_IRFs_Lending_Rates_Monthly_RW.png", replace width(6000)

graph combine g_cmp_3 g_ofg_3 g_lsap_3 g_dfg_3, cols(4) ycommon xcommon ///
    imargin(vsmall) graphregion(color(white)) name(row3, replace)
graph combine g_cmp_4 g_ofg_4 g_lsap_4 g_dfg_4, cols(4) ycommon xcommon ///
    imargin(vsmall) graphregion(color(white)) name(row4, replace)
graph combine row3 row4, cols(1) imargin(tiny) graphregion(color(white)) name(finalgraph2, replace)
graph export "J:\spillover\Figure7b_IRFs_Loan_Growth_Monthly_RW.png", replace width(6000)
