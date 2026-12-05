 '<a class="transaction-item biz-item px-4 py-3" data-id="' + esc(b.agreement.budgetID) + '" style="cursor:pointer;">' +
                '<div class="row align-items-center">' +
                  '<div class="col-auto" style="width:64px;"><div class="biz-logo">' + esc(initials) + '</div></div>' +
                  '<div class="col col-sm-5">' +
                    '<span class="d-block text-4">' + esc(b.agreement.name) + '</span>' +
                    '<span class="text-muted"><i class="fas fa-map-marker-alt text-1 mr-1"></i>' + esc(b.agreement.stockID) + '</span>' +
                  '</div>' +
                  '<div class="col-auto col-sm-3 d-none d-sm-block"><span class="text-muted">' + esc(b.agreement.category) + '</span></div>' +
                  '<div class="col-auto col-sm-2 d-none d-sm-block text-center text-4">' + esc(b.productCount ??  0) + '</div>' +
                  '<div class="col col-sm-2 text-right text-4">' + money(b.agreement.value) + '</div>' +
                '</div>' +
              '</a>'